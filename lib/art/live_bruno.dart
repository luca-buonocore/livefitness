import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../services/sounds.dart';
import 'bruno.dart';

/// Bruno alive: he breathes, looks around now and then, jumps when touched.
/// Exhausted he breathes slower and does not look around.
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
  late final AnimationController look = AnimationController(vsync: this, duration: const Duration(seconds: 7))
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

  @override
  Widget build(BuildContext context) {
    final tired = widget.pose == BrunoPose.esausto;
    final size = widget.size;
    return GestureDetector(
      onTap: _tap,
      child: AnimatedBuilder(
        animation: Listenable.merge([breath, look, jump]),
        builder: (_, child) {
          final b = math.sin(breath.value * 2 * math.pi);
          final bsy = 1 + b * (tired ? .012 : .025);
          final bsx = 1 - b * (tired ? .006 : .012);
          // a short glance to one side, then the other, then still
          final t = look.value;
          final glance = tired || jump.isAnimating
              ? 0.0
              : t < .08
                  ? math.sin(t / .08 * math.pi)
                  : (t > .5 && t < .58)
                      ? -math.sin((t - .5) / .08 * math.pi)
                      : 0.0;
          final j = jump.value;
          final (dx, dy, sx, sy, rot) = _pose(act, j);
          // the sigh leaves a small puff of air
          final puff = act == _Act.sigh && j > .45 && j < .9 ? (j - .45) / .45 : null;
          return Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            Transform.translate(
              offset: Offset((glance * .03 + dx) * size, dy * size),
              child: Transform(
                alignment: act == _Act.spin ? Alignment.center : Alignment.bottomCenter,
                transform: Matrix4.diagonal3Values(bsx * sx, bsy * sy, 1)..rotateZ(glance * .05 + rot),
                child: child,
              ),
            ),
            if (puff != null)
              Positioned(
                left: size * (.62 + puff * .18),
                top: size * (.5 - puff * .12),
                child: Opacity(
                  opacity: (1 - puff) * .8,
                  child: Container(
                    width: size * (.06 + puff * .08),
                    height: size * (.06 + puff * .08),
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

enum _Act { hop, spin, wiggle, boing, doubleHop, sigh, shrug, droop }
