import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../core/economy.dart';

/// How many people walk on the island: more as it grows.
int walkersFor(int days) => days <= 0 ? 0 : math.min(2 + days ~/ 15, 12);

/// Small people walking the roads, from lot centre to lot centre.
class IslandWalkers extends StatefulWidget {
  const IslandWalkers({super.key, required this.days});
  final int days;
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
    if (islandSide(old.days) != islandSide(widget.days) || walkersFor(old.days) != walkersFor(widget.days)) _build();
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
    for (var k = 0; k < walkersFor(widget.days); k++) {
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

/// Light by the real hour: full day 8–17, warm at sunrise and sunset, blue at night.
List<double> daylightMatrix(double hour) {
  double mix(double a, double b, double t) => a + (b - a) * t.clamp(0.0, 1.0);
  // night (r, g, b scale) and warm (sunset) tints
  const day = (1.0, 1.0, 1.0), warm = (1.05, .86, .72), night = (.42, .5, .78);
  (double, double, double) c;
  if (hour >= 8 && hour < 17) {
    c = day;
  } else if (hour >= 17 && hour < 19) {
    final t = (hour - 17) / 2;
    c = (mix(day.$1, warm.$1, t), mix(day.$2, warm.$2, t), mix(day.$3, warm.$3, t));
  } else if (hour >= 19 && hour < 21) {
    final t = (hour - 19) / 2;
    c = (mix(warm.$1, night.$1, t), mix(warm.$2, night.$2, t), mix(warm.$3, night.$3, t));
  } else if (hour >= 6 && hour < 8) {
    final t = (hour - 6) / 2;
    c = (mix(night.$1, day.$1, t), mix(night.$2, day.$2, t), mix(night.$3, day.$3, t));
  } else {
    c = night;
  }
  return [
    c.$1, 0, 0, 0, 0, //
    0, c.$2, 0, 0, 0,
    0, 0, c.$3, 0, 0,
    0, 0, 0, 1, 0,
  ];
}

bool isDaylight(double hour) => hour >= 8 && hour < 17;
