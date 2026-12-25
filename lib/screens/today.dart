import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../art/bruno.dart';
import '../art/live_bruno.dart';
import '../art/pieces.dart';
import '../core/economy.dart';
import '../core/scene.dart';
import '../core/theme.dart';
import '../state/app_model.dart';
import 'history_screen.dart';
import 'home_tabs.dart';
import 'settings_screen.dart';

/// Home: the coloured stage on top (number, ring, Bruno), the day below.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final b = m.bruno;
    final now = m.clock();
    final color = sceneColor(b.mood, worry: b.worry);
    final toMidnight = 24 * 60 - (now.hour * 60 + now.minute);
    final nw = nextWonder(m.totalDays);
    final islandLine = m.hidden
        ? 'Nascosta. Una giornata e riappare com’era'
        : nw != null
            ? '${nw.name} in negozio tra ${giorni(nw.fromDay - m.totalDays)}'
            : 'Tutte le meraviglie sbloccate';
    final strip = _strip(m, b.mood);
    final exit = _exit(m, b.mood);
    return Scaffold(
      backgroundColor: LF.white,
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 600),
        color: color,
        child: SafeArea(
          bottom: false,
          child: ColoredBox(
            color: LF.white,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                _Stage(
                  m: m,
                  mood: b.mood,
                  pose: b.pose,
                  fade: b.fade,
                  line: b.line,
                  color: color,
                  turn: raysTurn(b.mood, worry: b.worry),
                  tag: ringTag(b.mood, progress: m.progress, minutesToMidnight: toMidnight),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (strip != null) ...[strip, const SizedBox(height: 12)],
                    if (exit != null) ...[exit, const SizedBox(height: 10)],
                    _Tiles(m: m),
                    const SizedBox(height: 10),
                    const Text('BASTA UNA DELLE TRE', style: LF.note13),
                    const SizedBox(height: 18),
                    _IslandLink(line: islandLine),
                    const SizedBox(height: 22),
                    Row(children: [
                      const Expanded(
                          child: Text('Ultimi 7 giorni',
                              style: TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w700))),
                      TextButton(
                        onPressed: () =>
                            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HistoryScreen())),
                        child: const Text('Storico'),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    _Calendar(model: m),
                  ]),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// One dry line on what happened, above Bruno's bubble.
  static Widget? _strip(AppModel m, Mood mood) {
    String? t;
    var bg = LF.ink;
    switch (mood) {
      case Mood.promemoria:
        t = 'LA GIORNATA SI CHIUDE A MEZZANOTTE';
      case Mood.congelato:
        t = 'IERI: CONGELAMENTO USATO · LA SERIE È SALVA';
      case Mood.ieri:
        t = 'IERI FERMO · IL CONTO RESTA ${m.totalDays}';
      case Mood.dramma:
        t = m.idle == hideIslandAfterIdle - 1
            ? 'DOMANI L’ISOLA SI NASCONDE · TORNA E RIAPPARE COM’ERA'
            : '${m.idle} GIORNI FERMO · IL CONTO RESTA ${m.totalDays}';
      case Mood.nascosta:
        t = 'ISOLA NASCOSTA · UNA GIORNATA E RIAPPARE COM’ERA';
      case Mood.ritorno:
        t = 'L’ISOLA È DI NUOVO TUA';
        bg = LF.green;
      default:
        return null;
    }
    return Container(
      color: bg,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Text(t,
          style: const TextStyle(
              fontFamily: LF.font, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .6, color: LF.white)),
    );
  }

  /// In the yellow and the red one way out, always green.
  static Widget? _exit(AppModel m, Mood mood) {
    final String t;
    switch (mood) {
      case Mood.promemoria:
        t = '${fmtInt(m.stepsMissing)} PASSI E LA GIORNATA È FATTA';
      case Mood.dramma || Mood.nascosta:
        t = 'SI TORNA CON ${fmtInt(stepsGoal)} PASSI';
      default:
        return null;
    }
    return Container(
      decoration: const BoxDecoration(
        color: LF.green,
        border: Border(bottom: BorderSide(color: Color(0xFF0A6B3C), width: 4)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      alignment: Alignment.center,
      child: Text(t,
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontFamily: LF.font, fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: .8, color: LF.white)),
    );
  }
}

// ---------------------------------------------------------------------------
// The stage
// ---------------------------------------------------------------------------

class _Stage extends StatefulWidget {
  const _Stage({
    required this.m,
    required this.mood,
    required this.pose,
    required this.fade,
    required this.line,
    required this.color,
    required this.turn,
    required this.tag,
  });
  final AppModel m;
  final Mood mood;
  final BrunoPose pose;
  final double fade;
  final String line;
  final Color color;
  final double turn;
  final String? tag;
  @override
  State<_Stage> createState() => _StageState();
}

class _StageState extends State<_Stage> with TickerProviderStateMixin {
  late final AnimationController spin = AnimationController(vsync: this, duration: const Duration(seconds: 40));
  late final AnimationController beat =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();
  late final AnimationController fill =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..forward();
  late final AnimationController plus =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  bool get party => widget.mood == Mood.festa || widget.mood == Mood.ritorno;

  @override
  void initState() {
    super.initState();
    _spin();
    if (party) plus.forward();
  }

  void _spin() {
    if (widget.turn <= 0) {
      spin.stop();
      return;
    }
    spin.duration = Duration(milliseconds: (widget.turn * 1000).round());
    spin.repeat();
  }

  @override
  void didUpdateWidget(covariant _Stage old) {
    super.didUpdateWidget(old);
    if (old.turn != widget.turn) _spin();
    if (old.mood != widget.mood) {
      fill.forward(from: 0);
      if (party) plus.forward(from: 0);
    }
  }

  @override
  void dispose() {
    spin.dispose();
    beat.dispose();
    fill.dispose();
    plus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final red = widget.mood == Mood.dramma || widget.mood == Mood.nascosta;
    const white = TextStyle(fontFamily: LF.font, color: LF.white, fontWeight: FontWeight.w800);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 600),
      color: widget.color,
      child: ClipRect(
        child: Stack(children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: spin,
              builder: (_, _) => CustomPaint(painter: _Rays(spin.value * 2 * math.pi)),
            ),
          ),
          if (party)
            Positioned.fill(
              child: AnimatedBuilder(
                animation: beat,
                builder: (_, _) => CustomPaint(painter: _Sparks(beat.value)),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 6, 22),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                // the streak in front: the total is the big number below
                Semantics(
                  label: 'Serie di ${m.streak} ${m.streak == 1 ? 'giorno' : 'giorni'}, moltiplicatore ${formatMult(multiplier(m.streak))}',
                  excludeSemantics: true,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    CustomPaint(size: const Size(20, 22), painter: _Kettlebell()),
                    const SizedBox(width: 6),
                    Text('${m.streak}', style: white.copyWith(fontSize: 24, height: 1)),
                    const SizedBox(width: 5),
                    Text(m.streak == 1 ? 'giorno\ndi fila' : 'giorni\ndi fila',
                        style: white.copyWith(fontSize: 11, fontWeight: FontWeight.w700, height: 1.1)),
                    const SizedBox(width: 10),
                    Container(
                      color: LF.white,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Text('×${formatMult(multiplier(m.streak))}',
                          style: TextStyle(
                              fontFamily: LF.font, fontSize: 14, fontWeight: FontWeight.w800, color: widget.color)),
                    ),
                  ]),
                ),
                const Spacer(),
                const Icon(Icons.ac_unit, size: 16, color: LF.white),
                const SizedBox(width: 3),
                Text('${m.freezes}', style: white.copyWith(fontSize: 14)),
                const SizedBox(width: 10),
                const CoinIcon(size: 16),
                const SizedBox(width: 4),
                Text('${m.plates}', style: white.copyWith(fontSize: 14)),
                IconButton(
                  tooltip: 'Impostazioni',
                  color: LF.white,
                  onPressed: () =>
                      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
                  icon: const Icon(Icons.settings_outlined),
                ),
              ]),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${m.totalDays}', style: white.copyWith(fontSize: 68, height: .9, letterSpacing: -3)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(red ? 'GIORNI DI ALLENAMENTO\nRESTANO TUOI' : 'GIORNI DI\nALLENAMENTO',
                          style: white.copyWith(fontSize: 12, letterSpacing: 1.1, height: 1.25)),
                    ),
                  ),
                  if (party)
                    AnimatedBuilder(
                      animation: plus,
                      builder: (_, child) {
                        final t = Curves.elasticOut.transform(plus.value);
                        return Opacity(
                          opacity: plus.value.clamp(0.0, 1.0),
                          child: Transform.scale(scale: 2 - t, child: child),
                        );
                      },
                      child: Container(
                        color: LF.white,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        child: Text('+1',
                            style: TextStyle(
                                fontFamily: LF.font, fontSize: 18, fontWeight: FontWeight.w800, color: widget.color)),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: _Speech(widget.line),
              ),
              const SizedBox(height: 6),
              Center(child: LiveBruno(pose: widget.pose, fade: widget.fade, size: 176)),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: AnimatedBuilder(
                  animation: Listenable.merge([beat, fill]),
                  builder: (_, _) {
                    final p = m.progress * Curves.easeOut.transform(fill.value);
                    final glow =
                        widget.mood == Mood.promemoria ? .65 + .35 * (math.sin(beat.value * 2 * math.pi) + 1) / 2 : 1.0;
                    return Row(children: [
                      Expanded(
                        child: Opacity(
                          opacity: glow,
                          child: ProgressBar(value: p, height: 10, color: LF.white, track: const Color(0x4DFFFFFF)),
                        ),
                      ),
                      if (widget.tag != null) ...[
                        const SizedBox(width: 10),
                        Text(widget.tag!,
                            style: const TextStyle(
                                fontFamily: LF.font,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                letterSpacing: .5,
                                color: LF.white)),
                      ],
                    ]);
                  },
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The streak's symbol: a kettlebell, flat and white like the rest of the stage.
class _Kettlebell extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final white = Paint()..color = LF.white;
    // the arched handle, wider than a padlock's
    canvas.drawPath(
        Path()
          ..moveTo(w * .3, h * .5)
          ..cubicTo(w * .02, h * .26, w * .1, h * .04, w * .5, h * .04)
          ..cubicTo(w * .9, h * .04, w * .98, h * .26, w * .7, h * .5),
        Paint()
          ..color = LF.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * .14);
    // round body on a flat base
    canvas.drawCircle(Offset(w * .5, h * .64), w * .4, white);
    canvas.drawRect(Rect.fromLTWH(w * .26, h * .86, w * .48, h * .14), white);
    // the window, as on the plates
    canvas.drawCircle(Offset(w * .5, h * .66), w * .12, Paint()..color = const Color(0x40000000));
  }

  @override
  bool shouldRepaint(_Kettlebell old) => false;
}

/// Bruno's comic bubble, with the tail pointing down at him.
class _Speech extends StatelessWidget {
  const _Speech(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            color: LF.white,
            border: Border.fromBorderSide(BorderSide(color: LF.ink, width: 2)),
            boxShadow: [BoxShadow(color: LF.ink, offset: Offset(0, 4))],
          ),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Text(text,
              style: const TextStyle(fontFamily: LF.font, fontSize: 18, fontWeight: FontWeight.w800, height: 1.28)),
        ),
        Positioned(
          bottom: -21,
          left: 0,
          right: 0,
          child: Center(child: CustomPaint(size: const Size(30, 22), painter: _Tail())),
        ),
      ]);
}

class _Tail extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width / 2, size.height)
      ..lineTo(size.width, 0);
    canvas.drawPath(path..close(), Paint()..color = LF.white);
    canvas.drawPath(
        Path()
          ..moveTo(0, 2)
          ..lineTo(size.width / 2, size.height)
          ..lineTo(size.width, 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = LF.ink);
  }

  @override
  bool shouldRepaint(_Tail old) => false;
}

/// Wide light rays from behind Bruno, like a sunburst.
class _Rays extends CustomPainter {
  _Rays(this.angle);
  final double angle;
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height - 22 - 40 - 88);
    final r = size.longestSide * 1.2;
    final paint = Paint()..color = const Color(0x14FFFFFF);
    const n = 14;
    for (var i = 0; i < n; i++) {
      final a = angle + i * 2 * math.pi / n;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + r * math.cos(a), c.dy + r * math.sin(a))
        ..lineTo(c.dx + r * math.cos(a + math.pi / n), c.dy + r * math.sin(a + math.pi / n))
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_Rays old) => old.angle != angle;
}

/// Four-point sparks that twinkle around the ring at the party.
class _Sparks extends CustomPainter {
  _Sparks(this.t);
  final double t;
  static const _spots = [
    [.18, .55, 0.0], [.82, .5, .3], [.12, .8, .6], [.88, .82, .15], [.3, .9, .45], [.72, .95, .75],
  ];
  @override
  void paint(Canvas canvas, Size size) {
    for (final s in _spots) {
      final k = (math.sin((t + s[2]) * 2 * math.pi) + 1) / 2;
      final c = Offset(size.width * s[0], size.height * s[1]);
      final r = 4 + 4 * k;
      final p = Paint()..color = LF.star.withValues(alpha: .35 + .65 * k);
      final path = Path()
        ..moveTo(c.dx, c.dy - r)
        ..quadraticBezierTo(c.dx, c.dy, c.dx + r, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + r)
        ..quadraticBezierTo(c.dx, c.dy, c.dx - r, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy - r);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_Sparks old) => old.t != t;
}

// ---------------------------------------------------------------------------
// Below the stage
// ---------------------------------------------------------------------------

class _Tiles extends StatelessWidget {
  const _Tiles({required this.m});
  final AppModel m;
  @override
  Widget build(BuildContext context) {
    final items = [
      ('PASSI', fmtInt(m.steps), m.steps / stepsGoal),
      ('PALESTRA', '${m.gymMin} min', m.gymMin / gymGoalMin),
      ('BICI', '${m.bikeMin} min', m.bikeMin / bikeGoalMin),
    ];
    var lead = 0;
    for (var i = 1; i < 3; i++) {
      if (items[i].$3 > items[lead].$3) lead = i;
    }
    return Row(children: [
      for (var i = 0; i < 3; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(child: _Tile(items[i].$1, items[i].$2, items[i].$3, lead: i == lead)),
      ],
    ]);
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.value, this.p, {required this.lead});
  final String label, value;
  final double p;
  final bool lead;
  @override
  Widget build(BuildContext context) {
    final done = p >= 1;
    return Semantics(
      label: '$label $value${done ? ', fatto' : ''}',
      excludeSemantics: true,
      child: Container(
        decoration: BoxDecoration(
          color: LF.white,
          border: Border.all(color: lead ? LF.ink : LF.line, width: 2),
        ),
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, style: LF.note13.copyWith(fontSize: 11, letterSpacing: .6))),
            if (done) const Icon(Icons.check_box, size: 16, color: LF.green),
          ]),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontFamily: LF.font, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          ProgressBar(value: p, height: 5),
        ]),
      ),
    );
  }
}

class _IslandLink extends StatelessWidget {
  const _IslandLink({required this.line});
  final String line;
  @override
  Widget build(BuildContext context) => Material(
        color: LF.ink,
        child: InkWell(
          onTap: () => HomeTabs.go(context, 1),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              const SizedBox(width: 44, height: 44, child: FittedBox(child: PieceArt('casab'))),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('La tua isola',
                      style: TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w800, color: LF.white)),
                  const SizedBox(height: 2),
                  Text(line,
                      style: const TextStyle(
                          fontFamily: LF.font, fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF7EF0B0))),
                ]),
              ),
              const Icon(Icons.chevron_right, color: LF.white),
            ]),
          ),
        ),
      );
}

const _wd = ['L', 'M', 'M', 'G', 'V', 'S', 'D'];

class _Calendar extends StatelessWidget {
  const _Calendar({required this.model});
  final AppModel model;
  @override
  Widget build(BuildContext context) {
    final h = model.history;
    final last = h.length >= 6 ? h.sublist(h.length - 6) : [...List.filled(6 - h.length, ''), ...h];
    final days = [...last, model.todayCounted ? 'on' : 'today'];
    final today = model.today;
    return Column(children: [
      Row(children: [
        for (var i = 0; i < 7; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: AspectRatio(
              aspectRatio: .85,
              child: Builder(builder: (_) {
                final d = today.subtract(Duration(days: 6 - i));
                final cell = DayCell(day: d.day, status: days[i].isEmpty ? '' : days[i], label: _wd[d.weekday - 1]);
                if (days[i].isEmpty) return cell;
                return GestureDetector(
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => HistoryScreen(initialDay: d))),
                  child: cell,
                );
              }),
            ),
          ),
        ],
      ]),
      const SizedBox(height: 10),
      Row(children: [
        _legend(const BoxDecoration(color: LF.green), 'attivo'),
        const SizedBox(width: 14),
        _legend(BoxDecoration(border: Border.all(color: LF.green, width: 2)), 'congelato'),
        const SizedBox(width: 14),
        _legend(BoxDecoration(color: LF.paper, border: Border.all(color: const Color(0xFFDADADA))), 'fermo'),
      ]),
    ]);
  }

  Widget _legend(BoxDecoration d, String t) => Row(children: [
        Container(width: 10, height: 10, decoration: d),
        const SizedBox(width: 6),
        Text(t, style: LF.note13.copyWith(fontWeight: FontWeight.w500)),
      ]);
}
