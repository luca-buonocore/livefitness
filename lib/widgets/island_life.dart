import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../core/economy.dart';

/// How many people walk on the island: more as it grows.
/// At night most people go home: one in five stays out.
int walkersFor(int days, {double night = 0}) {
  if (days <= 0) return 0;
  final n = math.min(2 + days ~/ 15, 12);
  return (n * (1 - .8 * night.clamp(0.0, 1.0))).round().clamp(night >= 1 ? 1 : 0, n);
}

/// Small people walking the roads, from lot centre to lot centre.
class IslandWalkers extends StatefulWidget {
  const IslandWalkers({super.key, required this.days, this.night = 0});
  final int days;
  final double night;
  @override
  State<IslandWalkers> createState() => _IslandWalkersState();
}

class _Walker {
  _Walker(this.from, this.to, this.color);
  (int, int) from, to;
  double t = 0;
  final Color color;
}

class _IslandWalkersState extends State<IslandWalkers> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _rng = math.Random();
  final List<_Walker> _walkers = [];
  Duration _last = Duration.zero;
  List<(int, int)> _roads = [];

  static const _shirts = [Color(0xFF0F8A4F), Color(0xFFE0533D), Color(0xFF2F6FDE), Color(0xFFF2B33D), Color(0xFF7A4FD1), Color(0xFF222222)];

  @override
  void initState() {
    super.initState();
    _build();
    _ticker.start();
  }

  @override
  void didUpdateWidget(covariant IslandWalkers old) {
    super.didUpdateWidget(old);
    if (islandSide(old.days) != islandSide(widget.days) ||
        walkersFor(old.days, night: old.night) != walkersFor(widget.days, night: widget.night)) {
      _build();
    }
  }

  void _build() {
    final n = islandSide(widget.days), o = (gridG - n) ~/ 2;
    _roads = [
      for (var i = o; i < o + n; i++)
        for (var j = o; j < o + n; j++)
          if (isRoad(i, j)) (i, j),
    ];
    _walkers.clear();
    if (_roads.isEmpty) return;
    for (var k = 0; k < walkersFor(widget.days, night: widget.night); k++) {
      final s = _roads[_rng.nextInt(_roads.length)];
      _walkers.add(_Walker(s, _nextFrom(s, null), _shirts[k % _shirts.length])..t = _rng.nextDouble());
    }
  }

  (int, int) _nextFrom((int, int) at, (int, int)? came) {
    final set = _roads.toSet();
    final opts = [
      for (final d in const [(1, 0), (-1, 0), (0, 1), (0, -1)])
        if (set.contains((at.$1 + d.$1, at.$2 + d.$2))) (at.$1 + d.$1, at.$2 + d.$2),
    ];
    if (opts.isEmpty) return at;
    // keep going straight more often than turning back
    final forward = opts.where((p) => p != came).toList();
    final pool = forward.isEmpty ? opts : forward;
    return pool[_rng.nextInt(pool.length)];
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero ? 0.0 : (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (dt == 0) return;
    for (final w in _walkers) {
      w.t += dt / 1.8; // one lot every 1,8 s
      while (w.t >= 1) {
        w.t -= 1;
        final prev = w.from;
        w.from = w.to;
        w.to = _nextFrom(w.to, prev);
      }
    }
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: CustomPaint(painter: _WalkersPainter(List.of(_walkers)), size: Size.infinite));
}

class _WalkersPainter extends CustomPainter {
  _WalkersPainter(this.walkers);
  final List<_Walker> walkers;

  @override
  void paint(Canvas canvas, Size size) {
    final list = [...walkers]..sort((a, b) => _depth(a).compareTo(_depth(b)));
    final p = Paint()..isAntiAlias = true;
    for (final w in list) {
      final u = w.from.$1 + (w.to.$1 - w.from.$1) * w.t;
      final v = w.from.$2 + (w.to.$2 - w.from.$2) * w.t;
      final x = gridX(u, v), y = gridY(u, v) + 14;
      final bob = (math.sin(w.t * math.pi * 4)).abs() * 1.5;
      p.color = const Color(0x33000000);
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 9, height: 4), p);
      p.color = w.color;
      canvas.drawRect(Rect.fromLTWH(x - 3, y - 11 - bob, 6, 8), p);
      p.color = const Color(0xFF3A2A1E);
      canvas.drawRect(Rect.fromLTWH(x - 3, y - 3 - bob, 2, 3 + bob), p);
      canvas.drawRect(Rect.fromLTWH(x + 1, y - 3 - bob, 2, 3 + bob), p);
      p.color = const Color(0xFFF1C9A5);
      canvas.drawCircle(Offset(x, y - 14 - bob), 3, p);
    }
  }

  double _depth(_Walker w) => w.from.$1 + w.from.$2 + (w.to.$1 + w.to.$2 - w.from.$1 - w.from.$2) * w.t;

  @override
  bool shouldRepaint(_WalkersPainter old) => true;
}

// ---------------------------------------------------------------------------
// Day and night by the real hour
// ---------------------------------------------------------------------------

double _ramp(double x, double a, double b) => ((x - a) / (b - a)).clamp(0.0, 1.0);

/// 0 in full day (8–18), 1 in full night (21:30–6), smooth at dusk and dawn.
double nightness(double hour) {
  if (hour >= 8 && hour < 18) return 0;
  if (hour >= 18 && hour < 21.5) return _ramp(hour, 18, 21.5);
  if (hour >= 6 && hour < 8) return 1 - _ramp(hour, 6, 8);
  return 1;
}

/// Warm light of sunset and sunrise: peaks around 18:45 and 6:45.
double warmth(double hour) {
  double bump(double c, double w) => (1 - ((hour - c).abs() / w)).clamp(0.0, 1.0);
  return math.max(bump(18.75, 1.9), bump(6.75, 1.1));
}

double hourNow() {
  final n = DateTime.now();
  return n.hour + n.minute / 60;
}

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t.clamp(0.0, 1.0))!;

/// The whole scene at a given hour: sky, header, text, stars.
class SkyLook {
  SkyLook(this.hour, List<int> daySky)
      : night = nightness(hour),
        warm = warmth(hour) {
    const nightTop = Color(0xFF070F24), nightMid = Color(0xFF15254A), nightLow = Color(0xFF0C1630);
    const warmTop = Color(0xFF5B6FB8), warmMid = Color(0xFFF5A06A), warmLow = Color(0xFFFFD9B0);
    // day -> sunset -> blue hour -> night
    const blueTop = Color(0xFF223476), blueMid = Color(0xFF5E5A9E), blueLow = Color(0xFFC28E9A);
    final dusk = (night * 2).clamp(0.0, 1.0), deep = ((night - .5) * 2).clamp(0.0, 1.0);
    Color at(Color day, Color w, Color b, Color n) => _mix(_mix(_mix(day, w, warm), b, dusk), n, deep);
    top = at(Color(daySky[0]), warmTop, blueTop, nightTop);
    mid = at(Color(daySky[1]), warmMid, blueMid, nightMid);
    low = at(const Color(0xFFFFFFFF), warmLow, blueLow, nightLow);
  }

  final double hour, night, warm;
  late final Color top, mid, low;

  bool get dark => top.computeLuminance() < .3;
  Color get text => dark ? const Color(0xFFF2F4FA) : const Color(0xFF0E0E0E);
  Color get textSoft => dark ? const Color(0xFFA9B4D0) : const Color(0xFF6E6E6E);

  /// Header fade colour (behind the title).
  Color get header => _mix(const Color(0xFFFFFFFF), top, night);

  /// Colour filter for the island itself.
  List<double> get matrix {
    const n = (.40, .48, .80), w = (1.06, .86, .72);
    double ch(int i) {
      final d = 1.0, wc = [w.$1, w.$2, w.$3][i], nc = [n.$1, n.$2, n.$3][i];
      final day = d + (wc - d) * warm * (1 - night);
      return day + (nc - day) * night;
    }

    return [
      ch(0), 0, 0, 0, 0, //
      0, ch(1), 0, 0, 0,
      0, 0, ch(2), 0, 0,
      0, 0, 0, 1, 0,
    ];
  }

  bool get tinted => night > 0 || warm > 0;
}

/// Stars and moon behind the island; they fade in with the night.
class NightSky extends StatelessWidget {
  const NightSky({super.key, required this.night, this.moonTop = 150});
  final double night;
  final double moonTop;
  @override
  Widget build(BuildContext context) => night <= 0
      ? const SizedBox.shrink()
      : IgnorePointer(child: CustomPaint(painter: _StarsPainter(night, moonTop), size: Size.infinite));
}

class _StarsPainter extends CustomPainter {
  _StarsPainter(this.night, this.moonTop);
  final double night, moonTop;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(7);
    final p = Paint();
    for (var i = 0; i < 90; i++) {
      final x = r.nextDouble() * size.width, y = r.nextDouble() * size.height * .62;
      final s = r.nextDouble();
      p.color = Color.fromRGBO(255, 255, 255, (night * night * (.35 + .65 * s) * (1 - y / (size.height * .7))).clamp(0, 1));
      canvas.drawRect(Rect.fromCenter(center: Offset(x, y), width: s > .85 ? 2.5 : 1.5, height: s > .85 ? 2.5 : 1.5), p);
    }
    // the moon rises when it is dark enough
    final moon = ((night - .55) / .45).clamp(0.0, 1.0);
    if (moon <= 0) return;
    final c = Offset(size.width - 64, moonTop);
    p.shader = RadialGradient(colors: [
      Color.fromRGBO(255, 244, 214, .28 * moon),
      const Color(0x00FFF4D6),
    ]).createShader(Rect.fromCircle(center: c, radius: 70));
    canvas.drawCircle(c, 70, p);
    p.shader = null;
    p.color = Color.fromRGBO(255, 246, 222, moon);
    canvas.drawCircle(c, 17, p);
  }

  @override
  bool shouldRepaint(_StarsPainter old) => old.night != night || old.moonTop != moonTop;
}

/// Lights of the village at night: street lamps, windows, the lighthouse.
/// Drawn above the darkened island so they stay bright.
class VillageLights extends StatelessWidget {
  const VillageLights({super.key, required this.pieces, required this.night});
  final List<({String k, double left, double top, double w, double h, double groundX, double groundY})> pieces;
  final double night;
  @override
  Widget build(BuildContext context) =>
      IgnorePointer(child: CustomPaint(painter: _LightsPainter(pieces, night), size: Size.infinite));
}

const _lit = {
  'casa', 'casab', 'cubo', 'palestra', 'castello', 'grattacielo', 'tempio', 'mulino', 'arena', 'velodromo', 'ruota',
};

class _LightsPainter extends CustomPainter {
  _LightsPainter(this.pieces, this.night);
  final List<({String k, double left, double top, double w, double h, double groundX, double groundY})> pieces;
  final double night;

  void _glow(Canvas c, Offset at, double r, Color col, double a) {
    final p = Paint()
      ..shader = RadialGradient(colors: [col.withValues(alpha: a), col.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: at, radius: r));
    c.drawCircle(at, r, p);
  }

  @override
  void paint(Canvas canvas, Size size) {
    const warm = Color(0xFFFFD27A);
    final g = night.clamp(0.0, 1.0);
    if (g <= 0) return;
    for (final p in pieces) {
      switch (p.k) {
        case 'lampione':
          // pool of light on the ground, then the bulb
          canvas.save();
          canvas.translate(p.groundX, p.groundY);
          canvas.scale(1, .5);
          _glow(canvas, Offset.zero, 34, warm, .45 * g);
          canvas.restore();
          _glow(canvas, Offset(p.left + p.w / 2, p.top + 6), 16, warm, .9 * g);
        case 'faro':
          _glow(canvas, Offset(p.left + p.w / 2, p.top + 14), 46, const Color(0xFFFFF1B8), .8 * g);
        case 'fontana':
          _glow(canvas, Offset(p.left + p.w / 2, p.top + p.h * .55), 40, const Color(0xFF9FD8FF), .35 * g);
        default:
          if (_lit.contains(p.k)) {
            _glow(canvas, Offset(p.left + p.w / 2, p.top + p.h * .6), math.max(p.w, p.h) * .42, warm, .38 * g);
          }
      }
    }
  }

  @override
  bool shouldRepaint(_LightsPainter old) => true;
}
