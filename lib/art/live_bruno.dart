import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/sounds.dart';
import 'bruno.dart';

/// Bruno alive. At rest he moves the way he feels: at the party he bounces,
/// happy he blinks, looks around and waves, waiting he gets fidgety, sad he
/// droops and sighs, exhausted he can barely keep his eyes open. Touched,
/// he reacts, never twice the same way in a row.
class LiveBruno extends StatefulWidget {
  const LiveBruno({super.key, required this.pose, this.fade = 0, this.size = 160});
  final BrunoPose pose;
  final double fade;
  final double size;
  @override
  State<LiveBruno> createState() => _LiveBrunoState();
}

class _LiveBrunoState extends State<LiveBruno> with TickerProviderStateMixin {
  late final AnimationController breath = AnimationController(vsync: this, duration: _breathFor(widget.pose))
    ..repeat();
  late final AnimationController look = AnimationController(vsync: this, duration: const Duration(seconds: 9))
    ..repeat();
  late final AnimationController jump = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));

  /// Which reaction the last tap started. They take turns, so two taps in a
  /// row never look the same; sad Bruno sighs, tired Bruno sighs deeper.
  _Act act = _Act.hop;
  int _turn = 0;

  static const _happy = [_Act.hop, _Act.spin, _Act.wiggle, _Act.boing, _Act.doubleHop];
  static const _down = [_Act.sigh, _Act.shrug, _Act.sigh, _Act.droop];
  static const _tired = [_Act.sigh, _Act.droop];

  static Duration _length(_Act a) => switch (a) {
        _Act.hop => const Duration(milliseconds: 650),
        _Act.spin => const Duration(milliseconds: 900),
        _Act.wiggle => const Duration(milliseconds: 700),
        _Act.boing => const Duration(milliseconds: 800),
        _Act.doubleHop => const Duration(milliseconds: 1000),
        _Act.sigh => const Duration(milliseconds: 2300),
        _Act.shrug => const Duration(milliseconds: 1100),
        _Act.droop => const Duration(milliseconds: 1600),
      };

  static Duration _breathFor(BrunoPose p) =>
      Duration(milliseconds: p == BrunoPose.esausto ? 4200 : p == BrunoPose.esulta ? 1600 : 2800);

  @override
  void didUpdateWidget(covariant LiveBruno old) {
    super.didUpdateWidget(old);
    if (old.pose != widget.pose) {
      breath
        ..duration = _breathFor(widget.pose)
        ..repeat();
      _turn = 0;
    }
  }

  @override
  void dispose() {
    breath.dispose();
    look.dispose();
    jump.dispose();
    super.dispose();
  }

  void _tap() {
    if (jump.isAnimating) return;
    final list = switch (widget.pose) {
      BrunoPose.esausto => _tired,
      BrunoPose.deluso || BrunoPose.offeso => _down,
      _ => widget.fade >= .5 ? _down : _happy,
    };
    act = list[_turn % list.length];
    _turn++;
    if (act != _Act.sigh && act != _Act.droop) Sounds.instance.tap();
    jump
      ..duration = _length(act)
      ..forward(from: 0);
  }

  /// Offset (in sizes), scale x, scale y and rotation for reaction [a] at [j].
  static (double dx, double dy, double sx, double sy, double rot) _pose(_Act a, double j) {
    if (j == 0) return (0, 0, 1, 1, 0);
    final s = math.sin, pi = math.pi;
    switch (a) {
      case _Act.hop:
        final up = s(j * pi) * (1 - j * .3);
        final sq = j < .12 ? 1 - s(j / .12 * pi) * .08 : 1.0;
        return (0, -up * .22, 1 / sq, sq, s(j * 2 * pi) * .06);
      case _Act.spin:
        final up = s(j * pi) * .18;
        return (0, -up, 1, 1, Curves.easeInOut.transform(j) * 2 * pi);
      case _Act.wiggle:
        final w = s(j * 6 * pi) * (1 - j);
        return (w * .04, 0, 1, 1, w * .14);
      case _Act.boing:
        final k = s(j * 3 * pi) * (1 - j) * .16;
        return (0, 0, 1 - k * .6, 1 + k, 0);
      case _Act.doubleHop:
        final h = j < .5 ? s(j * 2 * pi) : s((j - .5) * 2 * pi) * .6;
        return (0, -h * .18, 1, 1, (j < .5 ? -1 : 1) * s(j * 2 * pi) * .05);
      case _Act.sigh:
        // breathe in slowly, hold, let it all out and sag, then come back
        double y;
        if (j < .35) {
          y = Curves.easeInOut.transform(j / .35) * .07;
        } else if (j < .45) {
          y = .07;
        } else if (j < .7) {
          y = .07 - Curves.easeOut.transform((j - .45) / .25) * .17;
        } else {
          y = -.10 * (1 - Curves.easeInOut.transform((j - .7) / .3));
        }
        return (0, 0, 1 - y * .5, 1 + y, y < 0 ? y * .5 : 0);
      case _Act.shrug:
        final k = s(j * pi);
        return (0, -k * .03, 1 + k * .05, 1 - k * .04, s(j * 2 * pi) * .05);
      case _Act.droop:
        final k = j < .4 ? Curves.easeOut.transform(j / .4) : 1 - Curves.easeInOut.transform((j - .4) / .6);
        return (k * .03, k * .02, 1 + k * .04, 1 - k * .07, k * .16);
    }
  }

  _Mood get _mood => switch (widget.pose) {
        BrunoPose.esulta => _Mood.party,
        BrunoPose.esausto => _Mood.tired,
        BrunoPose.deluso || BrunoPose.offeso => _Mood.sad,
        _ => widget.fade >= .2 ? _Mood.waiting : _Mood.happy,
      };

  /// A bump that rises and falls inside [a]..[b] of the loop.
  static double _bump(double t, double a, double b) =>
      t < a || t > b ? 0 : math.sin((t - a) / (b - a) * math.pi);

  /// The idle loop of each mood: offset, scale, rotation and eyelids
  /// (0 open, 1 shut).
  static (double dx, double dy, double sx, double sy, double rot, double lid) _idle(
      _Mood m, double breath, double t) {
    final b = math.sin(breath * 2 * math.pi);
    switch (m) {
      case _Mood.party:
        // bouncing on the spot, two little hops then a big one
        final hop = _bump(t, .0, .12) * .05 + _bump(t, .2, .32) * .05 + _bump(t, .45, .65) * .14;
        final land = _bump(t, .65, .72) * .06;
        return (math.sin(t * 4 * math.pi) * .01, -hop, 1 + land, 1 - land + b * .02, math.sin(t * 4 * math.pi) * .04, 0);
      case _Mood.happy:
        // breathing, a look to each side, a blink or two, a small wave
        final glance = _bump(t, .1, .18) - _bump(t, .55, .63);
        final blink = math.max(_bump(t, .3, .33), _bump(t, .8, .83));
        final wave = math.sin(t * 2 * math.pi * 6) * _bump(t, .4, .52) * .05;
        return (glance * .03, 0, 1 - b * .012, 1 + b * .025, glance * .05 + wave, blink);
      case _Mood.waiting:
        // fidgety: bobs on the feet, looks around more often
        final bob = (_bump(t, .2, .26) + _bump(t, .28, .34)) * .025;
        final glance = _bump(t, .05, .12) - _bump(t, .4, .47) + _bump(t, .7, .77);
        final blink = math.max(_bump(t, .5, .53), _bump(t, .9, .93));
        return (glance * .035, -bob, 1 - b * .012, 1 + b * .02, glance * .06, blink);
      case _Mood.sad:
        // head down, slow sway, eyelids heavy, a sigh now and then
        final sigh = _bump(t, .6, .8);
        final sway = math.sin(t * 2 * math.pi) * .02;
        final blink = _bump(t, .25, .3);
        return (sway * .5, sigh * .02, 1 + sigh * .03, .985 + b * .012 - sigh * .05, -.05 + sway, .25 + blink * .75);
      case _Mood.tired:
        // slumped, slow, eyes half shut and closing, a heavy sigh
        final doze = _bump(t, .35, .6);
        final sigh = _bump(t, .75, .95);
        return (0, .02 + sigh * .02, 1.02 + sigh * .03, .96 + b * .01 - sigh * .05, .07 * math.sin(t * 2 * math.pi) - .06, .5 + doze * .45);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final mood = _mood;
    // the eyelid has the body's own shading (stops c10, c7, c2 of the art)
    final lidColors = [
      shiftRedColor(const Color(0xFF9BF7C6), widget.fade),
      shiftRedColor(const Color(0xFF34D67F), widget.fade),
      shiftRedColor(const Color(0xFF118048), widget.fade),
    ];
    final lidEdge = shiftRedColor(const Color(0xFF0E3B24), widget.fade);
    return GestureDetector(
      onTap: _tap,
      child: AnimatedBuilder(
        animation: Listenable.merge([breath, look, jump]),
        builder: (_, child) {
          final acting = jump.isAnimating;
          final (ix, iy, isx, isy, irot, ilid) = _idle(mood, breath.value, look.value);
          final j = jump.value;
          final (dx, dy, sx, sy, rot) = _pose(act, j);
          // during a reaction the idle loop steps aside, except breathing
          final k = acting ? .25 : 1.0;
          var lid = acting ? (act == _Act.sigh ? (j > .45 && j < .8 ? .7 : .3) : 0.0) : ilid;
          if (mood == _Mood.party) lid = 0;
          final puff = act == _Act.sigh && j > .45 && j < .9 ? (j - .45) / .45 : null;
          final tiredPuff = !acting && mood == _Mood.tired && look.value > .8 && look.value < .97
              ? (look.value - .8) / .17
              : null;
          final p = puff ?? tiredPuff;
          return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            Transform.translate(
              offset: Offset((ix * k + dx) * size, (iy * k + dy) * size),
              child: Transform(
                alignment: act == _Act.spin && acting ? Alignment.center : Alignment.bottomCenter,
                transform: Matrix4.diagonal3Values(
                    (1 + (isx - 1) * k) * sx, (1 + (isy - 1) * k) * sy, 1)
                  ..rotateZ(irot * k + rot),
                child: Stack(children: [
                  child!,
                  if (lid > .02)
                    Positioned.fill(child: CustomPaint(painter: _Lids(lid, lidColors, lidEdge))),
                ]),
              ),
            ),
            if (p != null)
              Positioned(
                left: size * (.62 + p * .18),
                top: size * (.5 - p * .12),
                child: Opacity(
                  opacity: (1 - p) * .8,
                  child: Container(
                    width: size * (.06 + p * .08),
                    height: size * (.06 + p * .08),
                    decoration: const BoxDecoration(color: Color(0xE6FFFFFF), shape: BoxShape.circle),
                  ),
                ),
              ),
          ]);
        },
        child: Bruno(pose: widget.pose, fade: widget.fade, size: size),
      ),
    );
  }
}

enum _Mood { party, happy, waiting, sad, tired }

/// Eyelids coming down over both eyes, in the 200×200 space of the art.
class _Lids extends CustomPainter {
  _Lids(this.closed, this.colors, this.edge);
  final double closed;
  final List<Color> colors;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 200;
    canvas.save();
    canvas.scale(k);
    // the body's radial gradient: centre at 36% 28% of its box, radius 78%
    final body = Paint()
      ..shader = RadialGradient(colors: colors, stops: const [0, .42, 1])
          .createShader(Rect.fromCircle(center: const Offset(82.6, 96.7), radius: 96.7));
    for (final cx in [75.0, 125.0]) {
      final eye = Rect.fromCenter(center: Offset(cx, 110), width: 38, height: 46);
      final lidY = eye.top + eye.height * closed.clamp(0.0, 1.0);
      canvas.save();
      canvas.clipPath(Path()..addOval(eye));
      canvas.drawRect(Rect.fromLTRB(eye.left - 1, eye.top - 1, eye.right + 1, lidY), body);
      canvas.restore();
      // the lid's edge, a soft curve
      final half = math.sqrt(math.max(0, 1 - math.pow((lidY - 110) / 23, 2))) * 19;
      if (half > 1) {
        canvas.drawLine(Offset(cx - half, lidY), Offset(cx + half, lidY),
            Paint()
              ..color = edge
              ..strokeWidth = 3
              ..strokeCap = StrokeCap.round);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Lids old) => old.closed != closed || old.colors.first != colors.first;
}

enum _Act { hop, spin, wiggle, boing, doubleHop, sigh, shrug, droop }
