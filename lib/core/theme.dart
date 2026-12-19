import 'package:material_ui/material_ui.dart';

/// Live brand, from brand/BRAND.md. Raggio 0 ovunque, Manrope, UI chiara.
abstract final class LF {
  static const green = Color(0xFF0F8A4F); // Smeraldo
  static const greenLight = Color(0xFF34D67F);
  static const greenDark = Color(0xFF0C7A45); // green text, buttons < 19 px
  static const white = Color(0xFFFFFFFF);
  static const paper = Color(0xFFF3F3F3);
  static const grey = Color(0xFF6E6E6E);
  static const ink = Color(0xFF0E0E0E);
  static const line = Color(0xFFE4E4E4);
  static const star = Color(0xFFFFD23F);
  static const brunoRed = Color(0xFFC11B15);
  static const mint = Color(0xFFE6F5EC);

  static const font = 'Manrope';

  static const title34 = TextStyle(
      fontFamily: font, fontSize: 34, fontWeight: FontWeight.w800, height: 1.2, letterSpacing: -0.6, color: ink);
  static const title28 = TextStyle(
      fontFamily: font, fontSize: 28, fontWeight: FontWeight.w800, height: 1.2, letterSpacing: -0.5, color: ink);
  static const sub22 = TextStyle(fontFamily: font, fontSize: 22, fontWeight: FontWeight.w700, height: 1.25, color: ink);
  static const body17 = TextStyle(fontFamily: font, fontSize: 17, fontWeight: FontWeight.w500, height: 1.5, color: ink);
  static const body15 = TextStyle(fontFamily: font, fontSize: 15, fontWeight: FontWeight.w500, height: 1.5, color: ink);
  static const note13 = TextStyle(fontFamily: font, fontSize: 13, fontWeight: FontWeight.w700, height: 1.35, color: grey);
  static const bubble = TextStyle(fontFamily: font, fontSize: 15, fontWeight: FontWeight.w700, height: 1.4, color: ink);

  static ThemeData theme() {
    const zero = RoundedRectangleBorder();
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: font,
      scaffoldBackgroundColor: white,
      colorScheme: ColorScheme.fromSeed(seedColor: green, brightness: Brightness.light).copyWith(
        primary: greenDark,
        surface: white,
        onSurface: ink,
      ),
      splashFactory: InkRipple.splashFactory,
    );
    return base.copyWith(
      textTheme: base.textTheme.apply(fontFamily: font, bodyColor: ink, displayColor: ink),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: zero,
          backgroundColor: greenDark,
          foregroundColor: white,
          disabledBackgroundColor: const Color(0xFFB8B8B8),
          disabledForegroundColor: white,
          minimumSize: const Size.fromHeight(56),
          textStyle: const TextStyle(fontFamily: font, fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: zero,
          foregroundColor: ink,
          side: const BorderSide(color: ink, width: 2),
          minimumSize: const Size(44, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          textStyle: const TextStyle(fontFamily: font, fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: zero,
          foregroundColor: grey,
          minimumSize: const Size(44, 44),
          textStyle: const TextStyle(fontFamily: font, fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      dialogTheme: const DialogThemeData(shape: zero, backgroundColor: white),
      bottomSheetTheme: const BottomSheetThemeData(shape: zero, backgroundColor: white),
      snackBarTheme: const SnackBarThemeData(shape: zero, behavior: SnackBarBehavior.floating),
    );
  }
}

/// "La barra": 48x6, square ends, under titles.
class Barra extends StatelessWidget {
  const Barra({super.key, this.color = LF.green, this.top = 8});
  final Color color;
  final double top;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: top),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: SizedBox(width: 48, height: 6, child: ColoredBox(color: color)),
        ),
      );
}

/// Flat 8 px progress bar, square ends.
class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.value, this.color = LF.green, this.height = 8, this.track = LF.paper});
  final double value;
  final Color color;
  final double height;
  final Color track;
  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (_, c) => Stack(children: [
            Positioned.fill(child: ColoredBox(color: track)),
            Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: c.maxWidth * value.clamp(0.0, 1.0),
                child: ColoredBox(color: color)),
          ]),
        ),
      );
}

/// Bruno speaks in a flat grey bubble.
class Bubble extends StatelessWidget {
  const Bubble(this.text, {super.key, this.style = LF.bubble});
  final String text;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => Container(
        color: LF.paper,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Text(text, style: style),
      );
}

/// Ink button outlined with 2 px border, as in the prototype.
class InkOutlineButton extends StatelessWidget {
  const InkOutlineButton(this.label,
      {super.key, required this.onPressed, this.selected = false, this.height = 48, this.pad = 12, this.size = 15});
  final String label;
  final VoidCallback? onPressed;
  final bool selected;
  final double height, pad, size;
  @override
  Widget build(BuildContext context) => OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: Size(44, height),
          padding: EdgeInsets.symmetric(horizontal: pad),
          textStyle: TextStyle(fontFamily: LF.font, fontSize: size, fontWeight: FontWeight.w700),
          backgroundColor: selected ? LF.ink : LF.white,
          foregroundColor: selected ? LF.white : LF.ink,
        ),
        child: Text(label, maxLines: 1),
      );
}

/// Solid black button.
class InkButton extends StatelessWidget {
  const InkButton(this.label, {super.key, required this.onPressed, this.height = 48});
  final String label;
  final VoidCallback? onPressed;
  final double height;
  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: LF.ink,
          minimumSize: Size(44, height),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          textStyle: const TextStyle(fontFamily: LF.font, fontSize: 16, fontWeight: FontWeight.w700),
        ),
        child: Text(label, maxLines: 1),
      );
}

bool reduceMotion(BuildContext context) => MediaQuery.of(context).disableAnimations;
