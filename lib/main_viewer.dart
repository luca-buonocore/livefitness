import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'core/economy.dart';
import 'core/social.dart';
import 'core/theme.dart';
import 'state/app_model.dart' show Placed;
import 'widgets/island_life.dart';
import 'widgets/island_view.dart';

/// The web page on livefitness.web.app:
///   /s/TOKEN   someone's island, read only
///   /i/CODE    an invite code, with how to use it
/// Build: flutter build web -t lib/main_viewer.dart
void main() => runApp(const ViewerApp());

class ViewerApp extends StatelessWidget {
  const ViewerApp({super.key});
  @override
  Widget build(BuildContext context) {
    final parts = Uri.base.pathSegments.where((s) => s.isNotEmpty).toList();
    final Widget home = parts.length == 2 && parts[0] == 's'
        ? SharedIsland(token: parts[1])
        : parts.length == 2 && parts[0] == 'i'
            ? InvitePage(code: cleanCode(parts[1]))
            : const _Landing();
    return MaterialApp(title: 'LiveFitness', debugShowCheckedModeBanner: false, theme: LF.theme(), home: home);
  }
}

const _project = 'livefitness';

/// Firestore REST: public read of shares/TOKEN, no SDK needed.
Future<Map<String, dynamic>?> fetchShare(String token) async {
  if (!RegExp(r'^[A-Z0-9]{6,20}$').hasMatch(token)) return null;
  final r = await http.get(Uri.parse(
      'https://firestore.googleapis.com/v1/projects/$_project/databases/(default)/documents/shares/$token'));
  if (r.statusCode != 200) return null;
  final fields = (jsonDecode(r.body) as Map<String, dynamic>)['fields'] as Map<String, dynamic>? ?? {};
  return {for (final e in fields.entries) e.key: _value(e.value as Map<String, dynamic>)};
}

Object? _value(Map<String, dynamic> v) {
  if (v.containsKey('stringValue')) return v['stringValue'];
  if (v.containsKey('integerValue')) return int.parse(v['integerValue'] as String);
  if (v.containsKey('doubleValue')) return (v['doubleValue'] as num).toDouble();
  if (v.containsKey('booleanValue')) return v['booleanValue'];
  if (v.containsKey('arrayValue')) {
    return [for (final x in (v['arrayValue']['values'] as List? ?? const [])) _value(x as Map<String, dynamic>)];
  }
  if (v.containsKey('mapValue')) {
    final f = v['mapValue']['fields'] as Map<String, dynamic>? ?? {};
    return {for (final e in f.entries) e.key: _value(e.value as Map<String, dynamic>)};
  }
  return null;
}

class SharedIsland extends StatelessWidget {
  const SharedIsland({super.key, required this.token});
  final String token;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: FutureBuilder<Map<String, dynamic>?>(
          future: fetchShare(token),
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final d = snap.data;
            if (d == null) {
              return const _Message(title: 'Isola non trovata', text: 'Il link non è più valido.');
            }
            final days = (d['days'] as int?) ?? 0;
            final placed = [
              for (final p in (d['placed'] as List? ?? const []))
                if (p is Map) Placed.fromJson(Map<String, dynamic>.from(p)),
            ];
            final st = styleById((d['style'] as String?) ?? 'smeraldo');
            final pub = PublicDay(
                day: (d['day'] as String?) ?? '2026-01-01', idle: (d['idle'] as int?) ?? 0, doneToday: d['doneToday'] == true);
            final now = DateTime.now();
            final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
            final hidden = islandHidden(pub.idleOn(today));
            // ?h=21.5 previews another hour
            final hour = double.tryParse(Uri.base.queryParameters['h'] ?? '') ?? hourNow();
            final look = SkyLook(hour, st.sky);
            final name = (d['name'] as String?) ?? '';
            final isle = (d['isle'] as String?) ?? '';
            return Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [look.top, look.mid, look.low],
                    stops: const [0, .55, 1]),
              ),
              child: Stack(children: [
                Positioned.fill(child: NightSky(night: look.night, moonTop: 170)),
                if (!hidden)
                  Positioned.fill(
                    child: IslandView(
                        days: days, placed: placed, style: st, hour: hour, insets: const EdgeInsets.only(top: 140, bottom: 90)),
                  ),
                Positioned(
                  left: 24,
                  right: 24,
                  top: 28,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(isle.isEmpty ? 'Un’isola LiveFitness' : isle, style: LF.title28.copyWith(color: look.text)),
                    const Barra(top: 10),
                    const SizedBox(height: 10),
                    Text('${name.isEmpty ? '' : '$name · '}$days giorni di allenamento',
                        style: LF.body15.copyWith(color: look.text)),
                  ]),
                ),
                if (hidden)
                  const Center(
                    child: _Message(
                        title: 'Isola nascosta', text: 'Torna visibile appena si allena di nuovo. Non si perde niente.'),
                  ),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 24,
                  child: Text('Ogni giorno di allenamento aggiunge un pezzo. Si vede soltanto: niente si può toccare.',
                      style: LF.note13.copyWith(color: look.textSoft)),
                ),
              ]),
            );
          },
        ),
      );
}

class InvitePage extends StatelessWidget {
  const InvitePage({super.key, required this.code});
  final String code;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Ci vediamo sull’isola', style: LF.title28),
                const Barra(top: 12),
                const SizedBox(height: 18),
                const Text('Il codice per aggiungerti:', style: LF.body15),
                const SizedBox(height: 8),
                SelectableText(isCode(code) ? code : '—',
                    style: const TextStyle(fontFamily: LF.font, fontSize: 44, fontWeight: FontWeight.w800, letterSpacing: 4)),
                const SizedBox(height: 18),
                const Text('1. Installa LiveFitness.\n2. Apri l’isola, poi Amici.\n3. Tocca “Ho un codice” e scrivilo.',
                    style: LF.body15),
              ]),
            ),
          ),
        ),
      );
}

class _Landing extends StatelessWidget {
  const _Landing();
  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: _Message(
              title: 'LiveFitness',
              text: '7.000 passi, 40 minuti in una palestra qualunque o 20 minuti di bici. Ogni giorno conta.'),
        ),
      );
}

class _Message extends StatelessWidget {
  const _Message({required this.title, required this.text});
  final String title, text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: LF.title28),
          const Barra(top: 12),
          const SizedBox(height: 14),
          Text(text, style: LF.body15),
        ]),
      );
}
