import 'package:material_ui/material_ui.dart';

import '../core/activity.dart';
import '../core/economy.dart';
import '../core/theme.dart';
import '../state/app_model.dart';

const _months = [
  'Gennaio', 'Febbraio', 'Marzo', 'Aprile', 'Maggio', 'Giugno',
  'Luglio', 'Agosto', 'Settembre', 'Ottobre', 'Novembre', 'Dicembre',
];

const _weekdays = ['Lunedì', 'Martedì', 'Mercoledì', 'Giovedì', 'Venerdì', 'Sabato', 'Domenica'];

String _k(int n) => n >= 10000
    ? '${(n / 1000).round()}k'
    : n >= 1000
        ? '${(n / 1000).toStringAsFixed(1).replaceAll('.', ',')}k'
        : '$n';

/// Every day since the start, a month at a time. Tap a day to see what it
/// held: steps, gym, bike.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, this.initialDay});

  /// Opens on this day (from the home's last seven days).
  final DateTime? initialDay;
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTime? month;
  DateTime? picked;

  @override
  void initState() {
    super.initState();
    final d = widget.initialDay;
    if (d != null) {
      picked = DateTime(d.year, d.month, d.day);
      month = DateTime(d.year, d.month);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final todayKey = dayKey(m.today);
    final status = <String, String>{
      for (var i = 0; i < m.history.length; i++) dayKey(m.dateOfHistory(i)): m.history[i],
      todayKey: m.todayCounted ? 'on' : 'today',
    };
    // what each day held; today is still going
    final log = <String, List<int>>{...m.dayLog, todayKey: [m.steps, m.gymMin, m.bikeMin]};
    final first = m.history.isEmpty ? m.today : m.dateOfHistory(0);
    final firstMonth = DateTime(first.year, first.month);
    final lastMonth = DateTime(m.today.year, m.today.month);
    final shown = month ?? lastMonth;
    final prefix = dayKey(shown).substring(0, 7);
    final inMonth = status.entries.where((e) => e.key.startsWith(prefix)).toList();
    final on = inMonth.where((e) => e.value == 'on').length;
    final ice = inMonth.where((e) => e.value == 'ice').length;
    var mSteps = 0, mGym = 0, mBike = 0;
    for (final e in log.entries) {
      if (!e.key.startsWith(prefix)) continue;
      mSteps += e.value[0];
      mGym += e.value[1];
      mBike += e.value[2];
    }
    final sel = picked != null && dayKey(picked!).startsWith(prefix) ? picked! : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Storico')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
        Row(children: [
          IconButton(
            tooltip: 'Mese prima',
            onPressed: shown.isAfter(firstMonth) ? () => setState(() => month = DateTime(shown.year, shown.month - 1)) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Text('${_months[shown.month - 1]} ${shown.year}',
                textAlign: TextAlign.center, style: LF.title28.copyWith(fontSize: 22)),
          ),
          IconButton(
            tooltip: 'Mese dopo',
            onPressed: shown.isBefore(lastMonth) ? () => setState(() => month = DateTime(shown.year, shown.month + 1)) : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          for (final d in const ['L', 'M', 'M', 'G', 'V', 'S', 'D'])
            Expanded(child: Text(d, textAlign: TextAlign.center, style: LF.note13)),
        ]),
        const SizedBox(height: 6),
        _MonthGrid(
          month: shown,
          status: status,
          log: log,
          selected: sel,
          onTap: (d) => setState(() => picked = d),
        ),
        const SizedBox(height: 16),
        if (sel != null)
          _DayDetail(
            day: sel,
            status: status[dayKey(sel)] ?? '',
            data: log[dayKey(sel)],
            isToday: dayKey(sel) == todayKey,
          )
        else
          const Text('Tocca un giorno per vedere cosa hai fatto.', style: LF.note13),
        const SizedBox(height: 20),
        const Text('IL MESE', style: TextStyle(fontFamily: LF.font, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1, color: LF.grey)),
        const SizedBox(height: 8),
        Row(children: [
          _Stat('$on', on == 1 ? 'giorno attivo' : 'giorni attivi'),
          _Stat(fmtInt(mSteps), 'passi'),
          _Stat('$mGym', 'min palestra'),
          _Stat('$mBike', 'min bici'),
        ]),
        if (ice > 0) ...[
          const SizedBox(height: 8),
          Text(ice == 1 ? '1 giorno coperto da un congelamento.' : '$ice giorni coperti da un congelamento.', style: LF.note13),
        ],
        const SizedBox(height: 14),
        Text('Totale: ${m.totalDays} giorni. Il numero non torna mai a zero.', style: LF.note13),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value, label;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontFamily: LF.font, fontSize: 20, fontWeight: FontWeight.w800, color: LF.ink)),
          Text(label, style: LF.note13.copyWith(fontSize: 12)),
        ]),
      );
}

/// What one day held: which activity closed it, and how far each one got.
class _DayDetail extends StatelessWidget {
  const _DayDetail({required this.day, required this.status, required this.data, required this.isToday});
  final DateTime day;
  final String status;
  final List<int>? data;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'on' => ('Allenato', LF.green),
      'ice' => ('Coperto da un congelamento', LF.greenDark),
      'today' => ('Oggi, ancora aperto', LF.ink),
      'off' => ('Fermo', LF.grey),
      _ => ('Prima dell’inizio', LF.grey),
    };
    final d = data;
    final rows = d == null
        ? null
        : [
            ('Passi', d[0], stepsGoal, '${fmtInt(d[0])} di ${fmtInt(stepsGoal)}'),
            ('Palestra', d[1], gymGoalMin, '${d[1]} di $gymGoalMin min'),
            ('Bici', d[2], bikeGoalMin, '${d[2]} di $bikeGoalMin min'),
          ];
    return Container(
      decoration: BoxDecoration(color: LF.white, border: Border.all(color: LF.ink, width: 2)),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('${_weekdays[day.weekday - 1]} ${day.day} ${_months[day.month - 1].toLowerCase()}',
            style: const TextStyle(fontFamily: LF.font, fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Row(children: [
          Container(width: 10, height: 10, color: color),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontFamily: LF.font, fontSize: 13, fontWeight: FontWeight.w800, color: color)),
        ]),
        const SizedBox(height: 12),
        if (rows == null)
          Text(
              status == 'off' || status == 'ice'
                  ? 'Nessun movimento registrato quel giorno.'
                  : 'Nessun dato per questo giorno.',
              style: LF.note13)
        else
          for (final (name, v, goal, text) in rows) ...[
            Row(children: [
              Expanded(
                child: Text(name,
                    style: TextStyle(
                        fontFamily: LF.font,
                        fontSize: 14,
                        fontWeight: v >= goal ? FontWeight.w800 : FontWeight.w700,
                        color: LF.ink)),
              ),
              if (v >= goal) ...[
                Container(
                  color: LF.green,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  child: const Text('FATTA',
                      style: TextStyle(fontFamily: LF.font, fontSize: 10, fontWeight: FontWeight.w800, color: LF.white, letterSpacing: .5)),
                ),
                const SizedBox(width: 8),
              ],
              Text(text, style: const TextStyle(fontFamily: LF.font, fontSize: 14, fontWeight: FontWeight.w700, color: LF.ink)),
            ]),
            const SizedBox(height: 6),
            SizedBox(
              height: 8,
              child: Stack(children: [
                const Positioned.fill(child: ColoredBox(color: LF.paper)),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  heightFactor: 1,
                  widthFactor: (v / goal).clamp(0.0, 1.0),
                  child: ColoredBox(color: v >= goal ? LF.green : LF.greenLight),
                ),
              ]),
            ),
            const SizedBox(height: 12),
          ],
      ]),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.month, required this.status, required this.log, required this.selected, required this.onTap});
  final DateTime month;
  final Map<String, String> status;
  final Map<String, List<int>> log;
  final DateTime? selected;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final lead = month.weekday - 1; // Monday first
    final n = DateTime(month.year, month.month + 1, 0).day;
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      children: [
        for (var i = 0; i < lead; i++) const SizedBox.shrink(),
        for (var d = 1; d <= n; d++)
          Builder(builder: (_) {
            final date = DateTime(month.year, month.month, d);
            final k = dayKey(date);
            final st = status[k] ?? '';
            final steps = log[k]?[0];
            return GestureDetector(
              onTap: st.isEmpty && log[k] == null ? null : () => onTap(date),
              child: DayCell(
                day: d,
                status: st,
                sub: steps != null && steps > 0 ? _k(steps) : null,
                selected: selected != null && dayKey(selected!) == k,
              ),
            );
          }),
      ],
    );
  }
}

/// One square of a calendar: green active, green outline frozen, grey idle,
/// black outline today.
class DayCell extends StatelessWidget {
  const DayCell({super.key, required this.day, required this.status, this.label, this.sub, this.selected = false});
  final int day;
  final String status;
  final String? label;

  /// Small line under the number (the day's steps, "8,1k").
  final String? sub;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final on = status == 'on', ice = status == 'ice', today = status == 'today', none = status.isEmpty;
    return Semantics(
      label: '$day: ${on ? 'attivo' : ice ? 'congelato' : today ? 'oggi' : none ? '' : 'fermo'}',
      excludeSemantics: true,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? LF.green : ice || none ? LF.white : LF.paper,
          border: selected
              ? Border.all(color: LF.star, width: 3)
              : today
              ? Border.all(color: LF.ink, width: 2)
              : ice
                  ? Border.all(color: LF.green, width: 2)
                  : null,
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (label != null)
            Text(label!, style: TextStyle(fontFamily: LF.font, fontSize: 11, fontWeight: FontWeight.w600, color: on ? LF.white : LF.grey)),
          Text('$day',
              style: TextStyle(
                  fontFamily: LF.font,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: on ? LF.white : ice ? LF.greenDark : none ? const Color(0xFFCCCCCC) : LF.grey)),
          if (sub != null)
            Text(sub!,
                style: TextStyle(
                    fontFamily: LF.font,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: on ? const Color(0xCCFFFFFF) : LF.grey)),
        ]),
      ),
    );
  }
}
