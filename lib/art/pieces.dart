import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'bruno.dart';
import 'svg_assets.dart';

/// Anchor of each piece: the point of the drawing that sits on the lot's
/// front corner (from the prototype).
const Map<String, Offset> pieceAnchor = {
  'casa': Offset(20, 42), 'casab': Offset(20, 42), 'cubo': Offset(28, 52), 'albero': Offset(12, 30),
  'torre': Offset(17, 72), 'palestra': Offset(56, 82), 'fontana': Offset(56, 62), 'arco': Offset(56, 84),
  'faro': Offset(20, 142), 'mulino': Offset(56, 132), 'ruota': Offset(56, 122), 'arena': Offset(56, 58),
  'castello': Offset(86, 150), 'cespuglio': Offset(11, 12), 'aiuola': Offset(17, 13), 'panchina': Offset(15, 19),
  'lampione': Offset(8, 41), 'bandiera': Offset(5, 35), 'manubrio': Offset(17, 15), 'bruno': Offset(24, 48),
  'colosso': Offset(150, 350),
  'piramide': Offset(56, 96),
  'tempio': Offset(56, 90),
  'grattacielo': Offset(22, 170),
  'giardino': Offset(56, 62),
  'velodromo': Offset(56, 50),
  'palma': Offset(12, 36),
  'bici': Offset(18, 18),
  'kettlebell': Offset(13, 24),
  'vasi': Offset(15, 16),
};

const Map<String, Size> pieceSize = {
  'casa': Size(40, 48), 'casab': Size(40, 48), 'cubo': Size(56, 64), 'albero': Size(24, 34),
  'torre': Size(34, 80), 'palestra': Size(112, 112), 'fontana': Size(112, 92), 'arco': Size(112, 100),
  'faro': Size(40, 150), 'mulino': Size(112, 150), 'ruota': Size(112, 140), 'arena': Size(112, 86),
  'castello': Size(172, 196), 'cespuglio': Size(22, 16), 'aiuola': Size(34, 22), 'panchina': Size(30, 24),
  'lampione': Size(16, 44), 'bandiera': Size(20, 38), 'manubrio': Size(34, 22), 'bruno': Size(48, 60),
  'colosso': Size(300, 380),
  'piramide': Size(112, 124),
  'tempio': Size(112, 120),
  'grattacielo': Size(44, 182),
  'giardino': Size(112, 92),
  'velodromo': Size(112, 82),
  'palma': Size(24, 40),
  'bici': Size(36, 24),
  'kettlebell': Size(26, 28),
  'vasi': Size(30, 22),
};

/// One island piece drawn at its natural size.
class PieceArt extends StatelessWidget {
  const PieceArt(this.k, {super.key});
  final String k;

  @override
  Widget build(BuildContext context) {
    final size = pieceSize[k]!;
    Widget svg(String s, double w, double h) =>
        SvgPicture.string(s, width: w, height: h, clipBehavior: Clip.none, excludeFromSemantics: true);
    final Widget child;
    if (k == 'bruno') {
      // the base first, then Bruno standing on it
      child = Stack(clipBehavior: Clip.none, children: [
        Positioned(left: 0, top: 36, child: svg(statueBaseSvg, 48, 24)),
        const Positioned(left: 0, top: 0, child: Bruno(pose: BrunoPose.esulta, size: 48)),
      ]);
    } else if (k == 'colosso') {
      child = Stack(clipBehavior: Clip.none, children: [
        Positioned(left: 0, top: 0, child: svg(colossoSvgs[0], 300, 300)),
        Positioned(left: 0, top: 0, child: svg(colossoSvgs[1], 300, 380)),
        const Positioned(left: 70, top: 94, child: Bruno(pose: BrunoPose.esulta, size: 160)),
        Positioned(left: 0, top: 0, child: svg(colossoSvgs[2], 300, 300)),
      ]);
    } else {
      child = svg(pieceSvg[k]!, size.width, size.height);
    }
    return SizedBox.fromSize(size: size, child: child);
  }
}

/// A piece scaled to fit a square box, standing on its base (shop cards).
class PieceThumb extends StatelessWidget {
  const PieceThumb(this.k, {super.key, this.box = 52});
  final String k;
  final double box;
  @override
  Widget build(BuildContext context) {
    final d = pieceSize[k]!;
    final s = (box / (d.width > d.height * .9 ? d.width : d.height * .9)).clamp(0.0, 1.1);
    return SizedBox(
      width: box + 8,
      height: box,
      child: ClipRect(
        child: OverflowBox(
          maxWidth: double.infinity,
          maxHeight: double.infinity,
          alignment: Alignment.bottomCenter,
          child: Transform.scale(scale: s, alignment: Alignment.bottomCenter, child: PieceArt(k)),
        ),
      ),
    );
  }
}

class CoinIcon extends StatelessWidget {
  const CoinIcon({super.key, this.size = 18});
  final double size;
  @override
  Widget build(BuildContext context) =>
      SvgPicture.string(coinSvg, width: size, height: size, excludeFromSemantics: true);
}

class ChestArt extends StatelessWidget {
  const ChestArt({super.key, required this.open});
  final bool open;
  @override
  Widget build(BuildContext context) => SvgPicture.string(open ? chestOpenSvg : chestClosedSvg,
      width: 200, height: 178, clipBehavior: Clip.none, excludeFromSemantics: true);
}

class PencilIcon extends StatelessWidget {
  const PencilIcon({super.key});
  @override
  Widget build(BuildContext context) =>
      SvgPicture.string(pencilSvg, width: 18, height: 18, excludeFromSemantics: true);
}
