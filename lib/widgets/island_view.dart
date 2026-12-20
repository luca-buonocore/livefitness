import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../art/pieces.dart';
import '../core/economy.dart';
import '../state/app_model.dart';
import 'island_life.dart';

const double worldW = 1120, worldH = 956;

/// Lots to highlight: yellow where a piece fits, red where the dragged piece
/// would not fit.
class LotHighlight {
  const LotHighlight({this.ok = const {}, this.bad = const {}});
  final Set<int> ok; // u * 100 + v
  final Set<int> bad;
}

/// The isometric island: tiles painted with a CustomPainter, pieces as SVG,
/// sorted by depth u + v. Pinch to zoom, drag to pan.
class IslandView extends StatefulWidget {
  const IslandView({
    super.key,
    required this.days,
    required this.placed,
    required this.style,
    this.insets = EdgeInsets.zero,
    this.highlight = const LotHighlight(),
    this.selectedId,
    this.ghost,
    this.ghostOk = true,
    this.drop,
    this.freshId,
    this.moveMode = false,
    this.grey = false,
    this.onTapLot,
    this.onTapPiece,
    this.onDragPiece,
    this.onDropPiece,
    this.controllerKey,
    this.hour,
    this.people = true,
  });

  final int days;
  final List<Placed> placed;
  final IslandStyle style;
  final EdgeInsets insets; // space covered by header and panel
  final LotHighlight highlight;
  final String? selectedId;
  final (int, int)? ghost;
  final bool ghostOk;

  /// A piece being dragged in from the drawer, drawn where it would land.
  final ({String k, int u, int v, int f, bool ok})? drop;
  final String? freshId;
  final bool moveMode;
  final bool grey;
  final void Function(int u, int v)? onTapLot;
  final void Function(String id)? onTapPiece;
  final void Function(String id, int u, int v)? onDragPiece;
  final void Function(String id)? onDropPiece;
  final GlobalKey<IslandViewState>? controllerKey;

  /// Hour for the light; null means the real hour now.
  final double? hour;
  final bool people;

  @override
  State<IslandView> createState() => IslandViewState();
}

class IslandViewState extends State<IslandView> {
  final _tc = TransformationController();
  final _worldKey = GlobalKey();
  Size? _viewport;
  int? _fittedSide;
  (double, double)? _grab; // offset between finger and piece lot

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  Offset get _focus {
    final v = _viewport!;
    final i = widget.insets;
    return Offset(v.width / 2, i.top + (v.height - i.top - i.bottom) / 2);
  }

  @override
  void didUpdateWidget(IslandView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // the drawer opened or closed: centre the island in the space left
    if (oldWidget.insets != widget.insets) fit();
  }

  double _fitScale() {
    final v = _viewport!;
    final n = islandSide(widget.days);
    return math.min(1.15, (v.width - 60) / (2 * n * tileW));
  }

  void fit() {
    if (_viewport == null) return;
    final s = _fitScale(), f = _focus;
    const cx = gridG * tileW, cy = gridTop + gridG * tileH;
    _tc.value = Matrix4.identity()
      ..translateByDouble(f.dx - cx * s, f.dy - cy * s, 0, 1)
      ..scaleByDouble(s, s, 1, 1);
    _fittedSide = islandSide(widget.days);
  }

  void zoomBy(double k) {
    if (_viewport == null) return;
    final f = _focus;
    final cur = _tc.value.getMaxScaleOnAxis();
    final target = (cur * k).clamp(.25, 6.0);
    final r = target / cur;
    _tc.value = Matrix4.identity()
      ..translateByDouble(f.dx, f.dy, 0, 1)
      ..scaleByDouble(r, r, 1, 1)
      ..translateByDouble(-f.dx, -f.dy, 0, 1)
      ..multiply(_tc.value);
  }

  Offset? _toWorld(Offset global) {
    final box = _worldKey.currentContext?.findRenderObject() as RenderBox?;
    return box?.globalToLocal(global);
  }

  /// The lot under a point on screen, for pieces dragged in from outside.
  (int, int)? lotAt(Offset global) => _lotAt(global);

  (int, int)? _lotAt(Offset global) {
    final w = _toWorld(global);
    if (w == null) return null;
    final g = worldToGrid(w.dx, w.dy);
    return (g.u.round(), g.v.round());
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final size = Size(c.maxWidth, c.maxHeight);
      if (_viewport != size || _fittedSide != islandSide(widget.days)) {
        _viewport = size;
        fit();
      }
      final items = [...widget.placed]..sort((a, b) {
          int z(Placed p) {
            if (p.id == widget.selectedId && widget.ghost != null) return 1 << 20;
            final (u, v) = p.id == widget.selectedId && widget.ghost != null ? widget.ghost! : (p.u, p.v);
            return (u + v + 2 * p.f) * 10;
          }

          return z(a) - z(b);
        });

      final look = SkyLook(widget.hour ?? hourNow(), widget.style.sky);
      final night = widget.moveMode ? 0.0 : look.night;
      Widget world = SizedBox(
        key: _worldKey,
        width: worldW,
        height: worldH,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _TilesPainter(
                days: widget.days,
                style: widget.style,
                highlight: widget.highlight,
              ),
            ),
          ),
          if (widget.people && !widget.grey && !widget.moveMode)
            Positioned.fill(child: IslandWalkers(days: widget.days, night: night)),
          for (final p in items) _piece(p),
          if (widget.drop case final d?) _dropPiece(d),
        ]),
      );

      world = GestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        onTapUp: widget.onTapLot == null
            ? null
            : (d) {
                final lot = _lotAt(d.globalPosition);
                if (lot != null) widget.onTapLot!(lot.$1, lot.$2);
              },
        child: world,
      );

      if (look.tinted && !widget.moveMode) {
        world = SizedBox(
          width: worldW,
          height: worldH,
          child: Stack(clipBehavior: Clip.none, children: [
            ColorFiltered(colorFilter: ColorFilter.matrix(look.matrix), child: world),
            if (!widget.grey) Positioned.fill(child: VillageLights(pieces: _lightSpots(items), night: night)),
          ]),
        );
      }

      if (widget.grey) {
        world = ColorFiltered(
          colorFilter: const ColorFilter.matrix([
            .2126, .7152, .0722, 0, 0, //
            .2126, .7152, .0722, 0, 0,
            .2126, .7152, .0722, 0, 0,
            0, 0, 0, .7, 0,
          ]),
          child: world,
        );
      }

      return InteractiveViewer(
        transformationController: _tc,
        constrained: false,
        boundaryMargin: const EdgeInsets.all(2000),
        minScale: .25,
        maxScale: 6,
        panEnabled: !widget.moveMode || widget.selectedId == null,
        child: world,
      );
    });
  }

  List<({String k, double left, double top, double w, double h, double groundX, double groundY})> _lightSpots(
          List<Placed> items) =>
      [
        for (final p in items)
          if (pieceAnchor[p.k] != null)
            (() {
              final a = pieceAnchor[p.k]!, sz = pieceSize[p.k]!;
              final cx = gridX(p.u, p.v), cy = gridTop + (p.u + p.v + p.f) * tileH;
              return (k: p.k, left: cx - a.dx, top: cy - a.dy, w: sz.width, h: sz.height, groundX: cx, groundY: cy);
            })(),
      ];

  Widget _dropPiece(({String k, int u, int v, int f, bool ok}) d) {
    final a = pieceAnchor[d.k]!;
    final cx = gridX(d.u, d.v), cy = gridTop + (d.u + d.v + d.f) * tileH;
    return Positioned(
      left: cx - a.dx,
      top: cy - a.dy - 8,
      child: IgnorePointer(child: Opacity(opacity: d.ok ? .95 : .5, child: PieceArt(d.k))),
    );
  }

  Widget _piece(Placed p) {
    final dragging = p.id == widget.selectedId && widget.ghost != null;
    final (u, v) = dragging ? widget.ghost! : (p.u, p.v);
    final a = pieceAnchor[p.k]!;
    final cx = gridX(u, v), cy = gridTop + (u + v + p.f) * tileH;
    final selected = p.id == widget.selectedId;

    Widget art = PieceArt(p.k);
    if (selected) {
      art = DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(border: Border.all(color: const Color(0xFFFFD23F), width: 2)),
        child: art,
      );
    }
    if (dragging && !widget.ghostOk) art = Opacity(opacity: .55, child: art);
    if (p.id == widget.freshId) {
      art = TweenAnimationBuilder<double>(
        key: ValueKey('fresh-${p.id}-$u-$v'),
        tween: Tween(begin: .3, end: 1),
        duration: const Duration(milliseconds: 650),
        curve: Curves.elasticOut,
        builder: (_, s, child) => Transform.scale(scale: s, alignment: Alignment(
            (a.dx / pieceSize[p.k]!.width) * 2 - 1, (a.dy / pieceSize[p.k]!.height) * 2 - 1), child: child),
        child: art,
      );
    }
    if (widget.moveMode) {
      art = GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: () => widget.onTapPiece?.call(p.id),
        onPanStart: (d) {
          widget.onTapPiece?.call(p.id);
          final w = _toWorld(d.globalPosition)!;
          final g = worldToGrid(w.dx, w.dy);
          _grab = (g.u - p.u, g.v - p.v);
        },
        onPanUpdate: (d) {
          final w = _toWorld(d.globalPosition)!;
          final g = worldToGrid(w.dx, w.dy);
          final gr = _grab ?? (0, 0);
          widget.onDragPiece?.call(p.id, (g.u - gr.$1).round(), (g.v - gr.$2).round());
        },
        onPanEnd: (_) {
          _grab = null;
          widget.onDropPiece?.call(p.id);
        },
        child: art,
      );
    } else {
      art = IgnorePointer(child: art);
    }
    return Positioned(left: cx - a.dx, top: cy - a.dy, child: art);
  }
}

class _TilesPainter extends CustomPainter {
  _TilesPainter({required this.days, required this.style, required this.highlight});
  final int days;
  final IslandStyle style;
  final LotHighlight highlight;

  @override
  void paint(Canvas canvas, Size size) {
    final n = islandSide(days), o = (gridG - n) ~/ 2;
    final paint = Paint()..isAntiAlias = true;
    // side faces first
    for (var i = o; i < o + n; i++) {
      for (var j = o; j < o + n; j++) {
        if (j == o + n - 1) {
          final x = gridX(i, j + 1), y = gridY(i, j + 1);
          paint.color = Color(style.edge[0]);
          canvas.drawPath(
              Path()
                ..moveTo(x, y)
                ..lineTo(x + 28, y + 14)
                ..lineTo(x + 28, y + 40)
                ..lineTo(x, y + 26)
                ..close(),
              paint);
        }
        if (i == o + n - 1) {
          final x = gridX(i + 1, j + 1), y = gridY(i + 1, j);
          paint.color = Color(style.edge[1]);
          canvas.drawPath(
              Path()
                ..moveTo(x, y + 14)
                ..lineTo(x + 28, y)
                ..lineTo(x + 28, y + 26)
                ..lineTo(x, y + 40)
                ..close(),
              paint);
        }
      }
    }
    for (var i = o; i < o + n; i++) {
      for (var j = o; j < o + n; j++) {
        final key = i * 100 + j;
        Color c;
        if (highlight.bad.contains(key)) {
          c = const Color(0xFFFF8A80);
        } else if (highlight.ok.contains(key)) {
          c = const Color(0xFFFFD23F);
        } else if (i == piazzaU && j == piazzaV) {
          c = const Color(0xFFFFFFFF);
        } else if (isRoad(i, j)) {
          c = Color(style.road[(i + j) % 2]);
        } else {
          c = Color(style.land[(i + j) % 2]);
        }
        final x = gridX(i, j + 1), y = gridY(i, j);
        paint.color = c;
        canvas.drawPath(
            Path()
              ..moveTo(x + 28, y)
              ..lineTo(x + 56, y + 14)
              ..lineTo(x + 28, y + 28)
              ..lineTo(x, y + 14)
              ..close(),
            paint);
      }
    }
  }

  @override
  bool shouldRepaint(_TilesPainter old) =>
      old.days != days || old.style != style || old.highlight != highlight;
}
