import 'package:material_ui/material_ui.dart';

import '../core/activity.dart';
import '../core/theme.dart';
import '../state/app_model.dart';

const _months = [
  'Gennaio', 'Febbraio', 'Marzo', 'Aprile', 'Maggio', 'Giugno',
  'Luglio', 'Agosto', 'Settembre', 'Ottobre', 'Novembre', 'Dicembre',
];

/// Every day since the start, a month at a time.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTime? month;

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final status = <String, String>{
      for (var i = 0; i < m.history.length; i++) dayKey(m.dateOfHistory(i)): m.history[i],
      dayKey(m.today): m.todayCounted ? 'on' : 'today',
    };
    final first = m.history.isEmpty ? m.today : m.dateOfHistory(0);
    final firstMonth = DateTime(first.year, first.month);
    final lastMonth = DateTime(m.today.year, m.today.month);
    final shown = month ?? lastMonth;
    final inMonth = status.entries.where((e) => e.key.startsWith(dayKey(shown).substring(0, 7))).toList();
    final on = inMonth.where((e) => e.value == 'on').length;
    final ice = inMonth.where((e) => e.value == 'ice').length;

    return Scaffold(
      appBar: AppBar(title: const Text('Storico')),
      body: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 32), children: [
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
        _MonthGrid(month: shown, status: status),
        const SizedBox(height: 18),
        Text('Attivi: $on · Congelati: $ice', style: LF.body15),
        const SizedBox(height: 6),
        Text('Totale: ${m.totalDays} giorni. Il numero non torna mai a zero.', style: LF.note13),
      ]),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({required this.month, required this.status});
  final DateTime month;
  final Map<String, String> status;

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
        for (var d = 1; d <= n; d++) DayCell(day: d, status: status[dayKey(DateTime(month.year, month.month, d))] ?? ''),
      ],
    );
  }
}

/// One square of a calendar: green active, green outline frozen, grey idle,
/// black outline today.
class DayCell extends StatelessWidget {
  const DayCell({super.key, required this.day, required this.status, this.label});
  final int day;
  final String status;
  final String? label;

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
          border: today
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
        ]),
      ),
    );
  }
}
