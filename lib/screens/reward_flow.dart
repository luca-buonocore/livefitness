import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../art/bruno.dart';
import '../art/pieces.dart';
import '../core/economy.dart';
import '../core/theme.dart';
import '../services/sounds.dart';
import '../services/widget_sync.dart';
import '../state/app_model.dart';

/// The reward, like Duolingo: one screen at a time, only "Continua".
class RewardFlow extends StatefulWidget {
  const RewardFlow({super.key, required this.onFinished});
  final VoidCallback onFinished;
  @override
  State<RewardFlow> createState() => _RewardFlowState();
}

class _RewardFlowState extends State<RewardFlow> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _next(AppModel m) {
    final ended = m.rewardNext(name: _name.text);
    if (ended) widget.onFinished();
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final step = m.rewardStep;
    if (step == null) return const SizedBox.shrink();
    final last = m.rewardIndex == m.reward.length - 1;
    final nameEmpty = step == RewardStep.name && _name.text.trim().isEmpty;
    final label = step == RewardStep.chest && !m.chestDone
        ? 'Apri il forziere'
        : step == RewardStep.name
            ? 'Fatto'
            : last
                ? 'Vai all’isola'
                : 'Continua';

    final Widget body = switch (step) {
      RewardStep.day => _DayScreen(m: m),
      RewardStep.coins => _CoinsScreen(m: m),
      RewardStep.chest => _ChestScreen(m: m),
      RewardStep.mile => _MileScreen(m: m),
      RewardStep.name => _NameScreen(controller: _name, onChanged: () => setState(() {})),
      RewardStep.widget => _WidgetScreen(m: m),
    };

    return Material(
      color: LF.white,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              for (var i = 0; i < m.reward.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                    child: SizedBox(
                        height: 6, child: ColoredBox(color: i <= m.rewardIndex ? LF.green : LF.line))),
              ],
            ]),
            const SizedBox(height: 28),
            Expanded(child: KeyedSubtree(key: ValueKey('${step.name}-${m.rewardDay}'), child: body)),
            FilledButton(
              onPressed: nameEmpty ? null : () => _next(m),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: Text(label),
            ),
            if (step == RewardStep.name) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  m.rewardLater();
                  widget.onFinished();
                },
                child: const Text('Più tardi'),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Runs once on entry; with reduce motion it starts at the end.
mixin _Staged<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  late final AnimationController ctl;
  Duration get duration;

  /// Sounds at fractions of the animation.
  List<(double, VoidCallback)> get cues => const [];
  int _cue = 0;

  @override
  void initState() {
    super.initState();
    ctl = AnimationController(vsync: this, duration: duration);
    final cs = cues;
    if (cs.isNotEmpty) {
      ctl.addListener(() {
        while (_cue < cs.length && ctl.value >= cs[_cue].$1) {
          cs[_cue].$2();
          _cue++;
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ctl.status == AnimationStatus.dismissed) {
      ctl.forward();
    }
  }

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  double seg(double a, double b, [Curve c = Curves.easeOut]) =>
      c.transform(((ctl.value - a) / (b - a)).clamp(0.0, 1.0));
}

// ---------------------------------------------------------------------------
// 1. Day detected
// ---------------------------------------------------------------------------

class _DayScreen extends StatefulWidget {
  const _DayScreen({required this.m});
  final AppModel m;
  @override
  State<_DayScreen> createState() => _DayScreenState();
}

class _DayScreenState extends State<_DayScreen> with SingleTickerProviderStateMixin, _Staged {
  @override
  Duration get duration => const Duration(milliseconds: 1100);

  @override
  List<(double, VoidCallback)> get cues => [(0.05, Sounds.instance.slam)];

  @override
  Widget build(BuildContext context) {
    final d = widget.m.rewardDay;
    final line = d == 1
        ? 'PRIMO GIORNO! Ecco la tua isola, tutta da costruire!'
        : d == 100
            ? 'CENTO GIORNI! Non ho parole!'
            : d == 1000
                ? 'MILLE GIORNI! Guarda come siamo diventati grossi!'
                : d % 10 == 0
                    ? 'GIORNO $d! Traguardo, e c’è pure un bonus!'
                    : d % 10 == 5
                        ? 'Giornata fatta! E oggi c’è un forziere!'
                        : '$d GIORNI DI ALLENAMENTO! Sono fierissimo di te!';
    return AnimatedBuilder(
      animation: ctl,
      builder: (_, _) {
        final jump = seg(0, .35, Curves.easeOutBack);
        final swap = seg(.35, .6, Curves.easeOutBack);
        final shown = ctl.value < .35 ? d - 1 : d;
        return Center(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Transform.translate(
                offset: Offset(0, -18 * math.sin(jump * math.pi)),
                child: const Bruno(pose: BrunoPose.esulta, size: 200),
              ),
              const SizedBox(height: 10),
              Transform.scale(
                scale: ctl.value < .35 ? 1 : .6 + .4 * swap,
                child: Text('$shown',
                    style: const TextStyle(
                        fontFamily: LF.font, fontSize: 88, fontWeight: FontWeight.w800, height: 1, letterSpacing: -3)),
              ),
              const SizedBox(height: 6),
              const Text('giorni di allenamento',
                  style: TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w700, color: LF.grey)),
              const SizedBox(height: 24),
              Opacity(
                opacity: seg(.55, .9),
                child: Bubble(line,
                    style: const TextStyle(
                        fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w700, height: 1.4, color: LF.ink)),
              ),
            ]),
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 2. Plates of the day
// ---------------------------------------------------------------------------

class _CoinsScreen extends StatefulWidget {
  const _CoinsScreen({required this.m});
  final AppModel m;
  @override
  State<_CoinsScreen> createState() => _CoinsScreenState();
}

class _CoinsScreenState extends State<_CoinsScreen> with SingleTickerProviderStateMixin, _Staged {
  @override
  Duration get duration => const Duration(milliseconds: 2700);

  @override
  List<(double, VoidCallback)> get cues =>
      [(0.3, Sounds.instance.slam), (0.55, Sounds.instance.coins), (0.8, Sounds.instance.coins)];

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final s = m.rewardStreak, mult = multiplier(s), lvl = ladderLevel(s), next = daysToNextLevel(s);
    const big = TextStyle(fontFamily: LF.font, fontSize: 40, fontWeight: FontWeight.w800, height: 1, letterSpacing: -1);
    final why = s >= 3 ? 'Serie di ${giorni(s)} di fila' : s == 1 ? 'Primo giorno di fila' : 'Serie di ${giorni(s)} di fila';
    final nextLine = next != null
        ? 'Ancora ${giorni(next)} di fila e diventa ×${formatMult(ladderMults[lvl + 1])}. '
            'Se salti, scende di un gradino, non a zero.'
        : 'Sei al massimo. Se salti, scende di un gradino, non a zero.';
    return AnimatedBuilder(
      animation: ctl,
      builder: (_, _) {
        final a = seg(0, .15), x = seg(.2, .28), slam = seg(.3, .47, Curves.easeOutBack);
        final tot = seg(.55, .75, Curves.easeOutBack), bank = seg(.78, .95);
        return SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 24),
            const Text('Piastre del giorno',
                style: TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w700, color: LF.grey)),
            const SizedBox(height: 18),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(
                  child: Opacity(
                    opacity: a,
                    child: Transform.scale(
                      scale: .6 + .4 * a,
                      child: Container(
                        color: LF.paper,
                        padding: const EdgeInsets.all(14),
                        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [CoinIcon(size: 24), SizedBox(width: 8), Text('10', style: big)]),
                          SizedBox(height: 6),
                          Text('giornata fatta', style: LF.note13),
                        ]),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Center(
                    child: Opacity(
                      opacity: x,
                      child: const Text('×', style: TextStyle(fontFamily: LF.font, fontSize: 28, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ),
                Expanded(
                  child: Opacity(
                    opacity: slam.clamp(0.0, 1.0),
                    child: Transform.rotate(
                      angle: (1 - slam) * -0.1,
                      child: Transform.scale(
                        scale: 2.2 - 1.2 * slam,
                        child: Container(
                          color: LF.greenDark,
                          padding: const EdgeInsets.all(14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(formatMult(mult), style: big.copyWith(color: LF.white)),
                            const SizedBox(height: 6),
                            Text(why, style: LF.note13.copyWith(color: LF.white)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 18),
            Opacity(
              opacity: tot.clamp(0.0, 1.0),
              child: Transform.translate(
                offset: Offset(0, 16 * (1 - tot)),
                child: Transform.scale(
                  scale: .7 + .3 * tot,
                  alignment: Alignment.centerLeft,
                  child: Row(children: [
                    const Text('=', style: TextStyle(fontFamily: LF.font, fontSize: 44, fontWeight: FontWeight.w800, color: LF.grey)),
                    const SizedBox(width: 14),
                    const CoinIcon(size: 44),
                    const SizedBox(width: 14),
                    Text('+${m.rewardEarned}',
                        style: const TextStyle(
                            fontFamily: LF.font, fontSize: 72, fontWeight: FontWeight.w800, height: 1, letterSpacing: -3)),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Opacity(
              opacity: bank,
              child: Transform.translate(
                offset: Offset(0, 10 * (1 - bank)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: LF.ink, width: 2))),
                    child: Row(children: [
                      const Expanded(child: Text('Nel salvadanaio', style: LF.body15)),
                      const CoinIcon(),
                      const SizedBox(width: 6),
                      Text('${m.plates}', style: const TextStyle(fontFamily: LF.font, fontSize: 15, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                  const SizedBox(height: 6),
                  Row(children: [
                    for (var i = 0; i < 4; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          SizedBox(height: 10, child: ColoredBox(color: i <= lvl ? LF.green : LF.line)),
                          const SizedBox(height: 6),
                          Text('×${formatMult(ladderMults[i])}',
                              style: TextStyle(
                                  fontFamily: LF.font,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: i == lvl ? LF.greenDark : LF.grey)),
                        ]),
                      ),
                    ],
                  ]),
                  const SizedBox(height: 10),
                  Text(nextLine, style: LF.note13.copyWith(fontSize: 14)),
                ]),
              ),
            ),
          ]),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 3. Chest
// ---------------------------------------------------------------------------

class _ChestScreen extends StatefulWidget {
  const _ChestScreen({required this.m});
  final AppModel m;
  @override
  State<_ChestScreen> createState() => _ChestScreenState();
}

class _ChestScreenState extends State<_ChestScreen> with TickerProviderStateMixin {
  late final AnimationController shake =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  late final AnimationController pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!widget.m.chestDone && !shake.isAnimating) {
      shake.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _ChestScreen old) {
    super.didUpdateWidget(old);
    if (widget.m.chestDone) {
      shake.stop();
      if (pop.status == AnimationStatus.dismissed) {
        Sounds.instance.chest();
        pop.forward();
      }
    }
  }

  @override
  void dispose() {
    shake.dispose();
    pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    if (m.chestDone && pop.status == AnimationStatus.dismissed) pop.value = 0;
    final g = m.chestGot;
    final text = !m.chestDone
        ? 'Toccalo per aprirlo.'
        : g != null && g.isDecoration
            ? 'Dentro: ${catalog[g.decoration]!.name}. È in magazzino, mettila dove vuoi.'
            : g != null
                ? 'Dentro: ${g.plates} piastre.'
                : '';
    return Center(
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(m.chestDone ? 'Forziere aperto' : 'Un forziere', style: LF.title28),
          const SizedBox(height: 16),
          if (!m.chestDone)
            Semantics(
              button: true,
              label: 'Apri il forziere',
              child: GestureDetector(
                onTap: m.openChest,
                child: AnimatedBuilder(
                  animation: shake,
                  builder: (_, child) {
                    // shake at the end of each cycle: 0..70% still, then wobble
                    final t = shake.value;
                    final a = t < .7 ? 0.0 : math.sin((t - .7) / .3 * math.pi * 4) * 0.07;
                    return Transform.rotate(angle: a, alignment: const Alignment(0, .8), child: child);
                  },
                  child: const ChestArt(open: false),
                ),
              ),
            )
          else
            AnimatedBuilder(
              animation: pop,
              builder: (_, child) {
                final v = pop.value;
                final s = v < .7 ? .3 + v / .7 * .8 : 1.1 - (v - .7) / .3 * .1;
                return Opacity(opacity: v.clamp(0.0, 1.0), child: Transform.scale(scale: s, child: child));
              },
              child: const ChestArt(open: true),
            ),
          const SizedBox(height: 16),
          SizedBox(
            height: 52,
            child: Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w700, height: 1.4)),
          ),
          const SizedBox(height: 8),
          const Text(
            'Uno ogni 10 giorni: al 5, al 15, al 25 e così via. Dentro da 10 a 40 piastre, '
            'oppure una decorazione (1 volta su 4).',
            textAlign: TextAlign.center,
            style: LF.note13,
          ),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 4. Milestone
// ---------------------------------------------------------------------------

class _MileScreen extends StatefulWidget {
  const _MileScreen({required this.m});
  final AppModel m;
  @override
  State<_MileScreen> createState() => _MileScreenState();
}

class _MileScreenState extends State<_MileScreen> with SingleTickerProviderStateMixin, _Staged {
  @override
  Duration get duration => const Duration(milliseconds: 900);

  @override
  List<(double, VoidCallback)> get cues => [(0.0, Sounds.instance.fanfare)];

  @override
  Widget build(BuildContext context) {
    final m = widget.m, d = m.rewardDay;
    final w = wonderUnlockedOn(d);
    final note = w == null
        ? 'Il bonus è già nel salvadanaio.'
        : m.plates >= w.price
            ? 'Ti bastano le piastre: la trovi in Negozio, tra le meraviglie.'
            : 'Ne mancano ${w.price - m.plates}: resta in negozio finché non le metti da parte.';
    return AnimatedBuilder(
      animation: ctl,
      builder: (_, _) {
        final a = seg(0, .5, Curves.easeOutBack), b = seg(.45, 1);
        return SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const SizedBox(height: 30),
            Text('TRAGUARDO · $d GIORNI', style: LF.note13.copyWith(letterSpacing: .5)),
            const SizedBox(height: 16),
            Opacity(
              opacity: a.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: .6 + .4 * a,
                alignment: Alignment.centerLeft,
                child: Row(children: [
                  const CoinIcon(size: 64),
                  const SizedBox(width: 14),
                  Text('+${milestoneBonus(d)}',
                      style: const TextStyle(
                          fontFamily: LF.font, fontSize: 72, fontWeight: FontWeight.w800, height: 1, letterSpacing: -3)),
                ]),
              ),
            ),
            const SizedBox(height: 16),
            const Text('piastre di bonus', style: TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            if (w != null)
              Opacity(
                opacity: b,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(color: LF.mint, border: Border.all(color: LF.green, width: 2)),
                  child: Row(children: [
                    PieceThumb(w.key, box: 80),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('NUOVO NEL NEGOZIO', style: LF.note13.copyWith(color: LF.greenDark)),
                        Text(w.name, style: const TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w800)),
                        Text('${w.price} piastre · ${w.foot}×${w.foot}', style: LF.note13.copyWith(color: LF.ink)),
                      ]),
                    ),
                  ]),
                ),
              ),
            const SizedBox(height: 16),
            Opacity(opacity: b, child: Text(note, style: LF.note13.copyWith(fontSize: 14))),
          ]),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// 6. Widget invite, like Duolingo: right after a good moment
// ---------------------------------------------------------------------------

class _WidgetScreen extends StatefulWidget {
  const _WidgetScreen({required this.m});
  final AppModel m;
  @override
  State<_WidgetScreen> createState() => _WidgetScreenState();
}

class _WidgetScreenState extends State<_WidgetScreen> {
  bool asked = false;

  Future<void> _add() async {
    final ok = await WidgetSync.requestPin();
    if (!mounted) return;
    setState(() => asked = ok);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.m.rewardDay;
    final android = Theme.of(context).platform == TargetPlatform.android;
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 10),
        const Center(child: Bruno(pose: BrunoPose.felice, size: 150)),
        const SizedBox(height: 18),
        const Text('Bruno sulla schermata Home', style: LF.title28),
        const Barra(top: 12),
        const SizedBox(height: 14),
        Text(
          'Con il widget vedi il numero, $d, e quanto manca a oggi senza aprire l’app. '
          'Chi lo tiene sulla Home salta meno giorni.',
          style: LF.body15,
        ),
        const SizedBox(height: 18),
        if (android)
          asked
              ? const Text('Fatto. Se il telefono chiede conferma, tocca Aggiungi.', style: LF.note13)
              : FilledButton.tonal(onPressed: _add, child: const Text('Aggiungi il widget'))
        else
          const Text(
            '1. Tieni premuto su uno spazio vuoto della Home.\n'
            '2. Tocca Modifica, poi Aggiungi widget.\n'
            '3. Cerca LiveFitness e scegli la misura.\n\n'
            'Sulla schermata di blocco: tieni premuto, Personalizza, poi tocca lo spazio sotto l’ora.',
            style: LF.body15,
          ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// 5. Island name
// ---------------------------------------------------------------------------

class _NameScreen extends StatelessWidget {
  const _NameScreen({required this.controller, required this.onChanged});
  final TextEditingController controller;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Come si chiama la tua isola?', style: LF.title28),
          const Barra(top: 12),
          const SizedBox(height: 14),
          const Text(
            'Lo vedi in alto sull’isola e lo vedono gli amici che passano a trovarti. Si cambia quando vuoi.',
            style: LF.body15,
          ),
          const SizedBox(height: 14),
          NameField(controller: controller, onChanged: onChanged),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final n in const ['Piastralandia', 'Kettle Bay', 'Isola Ferro'])
              InkOutlineButton(n, height: 40, onPressed: () {
                controller.text = n;
                onChanged();
              }),
          ]),
        ]),
      );
}

class NameField extends StatelessWidget {
  const NameField({super.key, required this.controller, required this.onChanged});
  final TextEditingController controller;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        maxLength: 22,
        onChanged: (_) => onChanged(),
        style: const TextStyle(fontFamily: LF.font, fontSize: 20, fontWeight: FontWeight.w800, color: LF.ink),
        decoration: const InputDecoration(
          labelText: 'NOME',
          hintText: 'Isola Ferro',
          hintStyle: TextStyle(fontFamily: LF.font, fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFFB8B8B8)),
          counterText: '',
          floatingLabelBehavior: FloatingLabelBehavior.always,
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: LF.ink, width: 2)),
          focusedBorder:
              OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: LF.green, width: 2)),
        ),
      );
}
