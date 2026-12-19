import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'svg_assets.dart';

/// Bruno never gets angry: like Duo he gets sad and exhausted.
enum BrunoPose { esulta, felice, deluso, offeso, esausto }

const _base = [
  '#0E3B24', '#0F7A42', '#118048', '#14904F', '#18A158', '#1CA95C',
  '#1EB466', '#34D67F', '#3ED98A', '#7EF0B0', '#9BF7C6', '#FF7E95',
];

/// Port of the prototype's `shift` in "rosso" mode: greens slide towards
/// red as [f] goes from 0 (green) to 0.9 (red #C11B15 on the brand green).
String shiftRed(String hex, double f) {
  final n = int.parse(hex.substring(1), radix: 16);
  final r0 = (n >> 16) / 255, g0 = ((n >> 8) & 255) / 255, b0 = (n & 255) / 255;
  final mx = math.max(r0, math.max(g0, b0)), mn = math.min(r0, math.min(g0, b0));
  double h = 0, s = 0, l = (mx + mn) / 2;
  if (mx != mn) {
    final d = mx - mn;
    s = l > .5 ? d / (2 - mx - mn) : d / (mx + mn);
    h = mx == r0
        ? (g0 - b0) / d + (g0 < b0 ? 6 : 0)
        : mx == g0
            ? (b0 - r0) / d + 2
            : (r0 - g0) / d + 4;
    h *= 60;
  }
  final t = math.min(1.0, f / .9);
  if (h > 90 && h < 200) {
    h = h + (2 - h) * t;
    l = math.min(.92, l + .12 * t);
  }
  final q = l < .5 ? l * (1 + s) : l + s - l * s, p = 2 * l - q;
  final hk = ((h % 360) + 360) % 360 / 360;
  double t2(double x) {
    x = (x + 1) % 1;
    if (x < 1 / 6) return p + (q - p) * 6 * x;
    if (x < .5) return q;
    if (x < 2 / 3) return p + (q - p) * (2 / 3 - x) * 6;
    return p;
  }

  String h2(double c) => (c * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#${h2(t2(hk + 1 / 3))}${h2(t2(hk))}${h2(t2(hk - 1 / 3))}';
}

Color shiftRedColor(Color c, double f) {
  final hex = '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  return Color(int.parse(shiftRed(hex, f).substring(1), radix: 16) | 0xFF000000);
}

/// Colour of the day, from brand green to red, for bars that go with Bruno.
Color dayColor(double fade) => shiftRedColor(const Color(0xFF0F8A4F), fade);

final Map<String, String> _cache = {};

String brunoSvg(BrunoPose pose, double fade) {
  final f = (fade * 20).round() / 20; // quantise for the cache
  final key = '${pose.name}-$f';
  return _cache.putIfAbsent(key, () {
    var s = brunoPoseSvg[pose.name]!.replaceAll('{{uid}}', 'b');
    for (var i = 11; i >= 0; i--) {
      s = s.replaceAll('{{c$i}}', shiftRed(_base[i], f));
    }
    return s;
  });
}

class Bruno extends StatelessWidget {
  const Bruno({super.key, required this.pose, this.fade = 0, this.size = 160});
  final BrunoPose pose;
  final double fade;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Bruno, ${pose.name}',
        image: true,
        child: SvgPicture.string(
          brunoSvg(pose, fade),
          width: size,
          height: size,
          clipBehavior: Clip.none,
          excludeFromSemantics: true,
        ),
      );
}
