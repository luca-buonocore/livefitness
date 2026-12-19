import 'package:material_ui/material_ui.dart';

import '../art/bruno.dart';
import '../art/live_bruno.dart';
import '../art/pieces.dart';
import '../core/economy.dart';
import '../core/theme.dart';
import '../state/app_model.dart';
import 'history_screen.dart';
import 'island_screen.dart';
import 'settings_screen.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final b = m.bruno;
    final nw = nextWonder(m.totalDays);
    final islandLine = m.hidden
        ? 'Nascosta: torna ad allenarti per rivederla'
        : nw != null
            ? '${nw.name} in negozio tra ${giorni(nw.fromDay - m.totalDays)}'
            : 'Tutte le meraviglie sbloccate';
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
          children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Oggi', style: LF.title34),
                  Barra(),
                ]),
              ),
              _PlatesChip(plates: m.plates),
              IconButton(
                tooltip: 'Impostazioni',
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
                icon: const Icon(Icons.settings_outlined),
              ),
            ]),
            const SizedBox(height: 18),
            Row(children: [
              LiveBruno(pose: b.pose, fade: b.fade, size: 112),
              const SizedBox(width: 12),
              Expanded(child: Bubble(b.line)),
            ]),
            const SizedBox(height: 18),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${m.totalDays}',
                  style: const TextStyle(
                      fontFamily: LF.font, fontSize: 72, fontWeight: FontWeight.w800, height: .9, letterSpacing: -2)),
              const SizedBox(width: 14),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('giorni di allenamento',
                        style: TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w700)),
                    Text('Congelamenti: ${m.freezes} di $maxFreezes', style: LF.body15.copyWith(color: LF.grey)),
                  ]),
                ),
              ),
            ]),
            const SizedBox(height: 18),
            _IslandLink(line: islandLine),
            const SizedBox(height: 18),
            const Divider(height: 1, color: LF.line),
            const SizedBox(height: 16),
            _Meter('Passi', '${fmtInt(m.steps)} di ${fmtInt(stepsGoal)}', m.steps / stepsGoal, dayColor(b.fade)),
            const SizedBox(height: 14),
            _Meter('Palestra', '${m.gymMin} di $gymGoalMin min', m.gymMin / gymGoalMin, dayColor(b.fade)),
            const SizedBox(height: 14),
            _Meter('Bici', '${m.bikeMin} di $bikeGoalMin min', m.bikeMin / bikeGoalMin, dayColor(b.fade)),
            const SizedBox(height: 12),
            const Text('BASTA UNA DELLE TRE · PALESTRA QUALUNQUE', style: LF.note13),
            const SizedBox(height: 16),
            const Divider(height: 1, color: LF.line),
            const SizedBox(height: 16),
            Row(children: [
              const Expanded(
                  child: Text('Ultimi 7 giorni',
                      style: TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w700))),
              TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const HistoryScreen())),
                child: const Text('Storico'),
              ),
            ]),
            const SizedBox(height: 6),
            _Calendar(model: m),
          ],
        ),
      ),
    );
  }
}

class _PlatesChip extends StatelessWidget {
  const _PlatesChip({required this.plates});
  final int plates;
  @override
  Widget build(BuildContext context) => Semantics(
        label: '$plates piastre',
        excludeSemantics: true,
        child: Container(
          decoration: BoxDecoration(color: LF.white, border: Border.all(color: LF.ink, width: 2)),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const CoinIcon(),
            const SizedBox(width: 6),
            Text('$plates', style: const TextStyle(fontFamily: LF.font, fontSize: 15, fontWeight: FontWeight.w800)),
          ]),
        ),
      );
}

class _IslandLink extends StatelessWidget {
  const _IslandLink({required this.line});
  final String line;
  @override
  Widget build(BuildContext context) => Material(
        color: LF.ink,
        child: InkWell(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const IslandScreen())),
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

class _Meter extends StatelessWidget {
  const _Meter(this.name, this.value, this.p, this.color);
  final String name, value;
  final double p;
  final Color color;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(name, style: const TextStyle(fontFamily: LF.font, fontSize: 15, fontWeight: FontWeight.w700))),
          Text(value, style: LF.body15.copyWith(color: LF.grey)),
        ]),
        const SizedBox(height: 6),
        ProgressBar(value: p, color: color),
      ]);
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
                return DayCell(day: d.day, status: days[i].isEmpty ? '' : days[i], label: _wd[d.weekday - 1]);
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
