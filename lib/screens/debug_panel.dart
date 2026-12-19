import 'package:material_ui/material_ui.dart';

import '../core/economy.dart';
import '../core/theme.dart';
import '../state/app_model.dart';

/// Hidden debug panel: fake sensors and the simulated clock.
/// Opens with a long press on the "Oggi" title (or on the day count on the
/// island).
Future<void> showDebugPanel(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: LF.white,
      builder: (_) => const DebugPanel(),
    );

class DebugPanel extends StatelessWidget {
  const DebugPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    Widget btn(String l, VoidCallback f, {bool on = false}) =>
        InkOutlineButton(l, onPressed: f, selected: on, height: 44);
    Widget stat(String k, String v, {Color? c}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(k, style: LF.note13),
          Text(v, style: TextStyle(fontFamily: LF.font, fontSize: 20, fontWeight: FontWeight.w800, color: c ?? LF.ink)),
        ]);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Expanded(child: Text('Simula la giornata', style: LF.sub22)),
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
              tooltip: 'Chiudi',
              style: IconButton.styleFrom(shape: const RoundedRectangleBorder(), backgroundColor: LF.paper),
            ),
          ]),
          const Barra(color: LF.ink),
          const SizedBox(height: 8),
          const Text('Dati finti: qui si prova il flusso, non i sensori.', style: LF.note13),
          const SizedBox(height: 14),
          Container(
            color: LF.paper,
            padding: const EdgeInsets.all(12),
            child: Wrap(spacing: 18, runSpacing: 10, children: [
              stat('PASSI', fmtInt(m.steps)),
              stat('PALESTRA', '${m.gymMin} min'),
              stat('BICI', '${m.bikeMin} min'),
              stat('GIORNI', '${m.totalDays}'),
              stat('SERIE', '${m.streak} ×${formatMult(multiplier(m.streak))}'),
              stat('PIASTRE', '${m.plates}'),
              stat('CONGEL.', '${m.freezes}'),
              stat('FERMO', giorni(m.idle)),
              stat('OGGI', m.todayCounted ? 'Attiva' : 'Ferma', c: m.todayCounted ? LF.greenDark : LF.grey),
            ]),
          ),
          const SizedBox(height: 14),
          const Text('SENSORI', style: LF.note13),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            btn('+1.000 passi', () => m.addSteps(1000)),
            btn('+3.000 passi', () => m.addSteps(3000)),
            btn('Palestra 40 min', m.gym40),
            btn('Bici 20 min', m.bike20),
          ]),
          const SizedBox(height: 14),
          const Text('ORA', style: LF.note13),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            btn('Mattina', () => m.setHour(9), on: m.hour < 12),
            btn('Pomeriggio', () => m.setHour(15), on: m.hour >= 12 && m.hour < 20),
            btn('Ore 20', () => m.setHour(20), on: m.hour >= 20),
          ]),
          const SizedBox(height: 14),
          const Text('CALENDARIO', style: LF.note13),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            btn('Giorno dopo', m.nextDay),
            btn('Salta un giorno', m.skipDay),
          ]),
          const SizedBox(height: 14),
          const Text('PARTI DA', style: LF.note13),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final d in const [0, 9, 14, 99]) btn('Giorno $d', () => m.preset(d)),
          ]),
          const SizedBox(height: 14),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Riduci movimento', style: LF.body15),
            value: m.debugReduceMotion,
            activeTrackColor: LF.green,
            onChanged: m.setReduceMotion,
          ),
          if (m.log.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              color: LF.paper,
              padding: const EdgeInsets.all(12),
              child: Text(m.log, style: LF.body15),
            ),
          ],
          const SizedBox(height: 14),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              m.reset();
            },
            child: const Text('Ricomincia da capo'),
          ),
        ]),
      ),
    );
  }
}
