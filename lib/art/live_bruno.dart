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

  static Duration _breathFor(BrunoPose p) =>
      Duration(milliseconds: p == BrunoPose.esausto ? 4200 : p == BrunoPose.esulta ? 1600 : 2800);

  @override
  void didUpdateWidget(covariant LiveBruno old) {
    super.didUpdateWidget(old);
    if (old.pose != widget.pose) {
      breath
        ..duration = _breathFor(widget.pose)
        ..repeat();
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
    Sounds.instance.tap();
    jump.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final tired = widget.pose == BrunoPose.esausto;
    return GestureDetector(
      onTap: _tap,
      child: AnimatedBuilder(
        animation: Listenable.merge([breath, look, jump]),
        builder: (_, child) {
          final b = math.sin(breath.value * 2 * math.pi);
          final sy = 1 + b * (tired ? .012 : .025);
          final sx = 1 - b * (tired ? .006 : .012);
          // a short glance to one side, then the other, then still
          final t = look.value;
          final glance = tired
              ? 0.0
              : t < .08
                  ? math.sin(t / .08 * math.pi)
                  : (t > .5 && t < .58)
                      ? -math.sin((t - .5) / .08 * math.pi)
                      : 0.0;
          final j = jump.value;
          final up = j == 0 ? 0.0 : math.sin(j * math.pi) * (1 - j * .3);
          final squash = j > 0 && j < .12 ? 1 - math.sin(j / .12 * math.pi) * .08 : 1.0;
          return Transform.translate(
            offset: Offset(glance * widget.size * .03, -up * widget.size * .22),
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.diagonal3Values(sx / squash, sy * squash, 1)
                ..rotateZ(glance * .05 + (j > 0 ? math.sin(j * 2 * math.pi) * .06 : 0)),
              child: child,
            ),
          );
        },
        child: Bruno(pose: widget.pose, fade: widget.fade, size: widget.size),
      ),
    );
  }
}
