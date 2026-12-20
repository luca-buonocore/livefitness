import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../core/theme.dart';
import '../services/cloud.dart';
import '../services/friends_hub.dart';
import '../services/permissions.dart';
import '../services/widget_sync.dart';
import '../state/app_model.dart';

/// Backup and restore, island link, account deletion. No account is needed
/// to use the app: one is made only for friends and the backup.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool busy = false;

  Cloud get cloud => Cloud.instance;

  void _say(String t) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _run(Future<void> Function() f) async {
    setState(() => busy = true);
    try {
      await f();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _backup(AppModel m) => _run(() async {
        final code = await cloud.enableBackup(m);
        if (!mounted) return;
        if (code == null) return _say('Serve la connessione a internet.');
        await _showCode(code);
      });

  Future<void> _showCode(String code) => showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: const Text('Codice di ripristino', style: LF.sub22),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Scrivilo da qualche parte. Su un telefono nuovo riporta isola, giorni e amici. '
                'Non si può vedere di nuovo.', style: LF.body15),
            const SizedBox(height: 14),
            SelectableText('${code.substring(0, 4)}-${code.substring(4, 8)}-${code.substring(8)}',
                style: const TextStyle(fontFamily: LF.font, fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 2)),
          ]),
          actions: [
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: code)),
              child: const Text('Copia'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fatto')),
          ],
        ),
      );

  Future<void> _restore(AppModel m) async {
    final c = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ripristina un backup', style: LF.sub22),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Quello che c’è ora su questo telefono viene sostituito dal backup.', style: LF.body15),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(hintText: 'XXXX-XXXX-XXXX'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annulla')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Ripristina')),
        ],
      ),
    );
    if (code == null) return;
    await _run(() async {
      final (state, err) = await cloud.restore(code);
      if (!mounted) return;
      if (state == null) return _say(err ?? 'Non riuscito.');
      m.restoreBackup(state);
      await FriendsHub.instance.start(m);
      _say('Backup ripristinato: ${m.totalDays} giorni.');
    });
  }

  Future<void> _share(AppModel m) => _run(() async {
        final link = await cloud.shareLink(m);
        if (!mounted) return;
        if (link == null) return _say('Serve la connessione a internet.');
        await SharePlus.instance.share(ShareParams(text: 'La mia isola su LiveFitness: $link'));
      });

  Future<void> _delete(AppModel m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminare l’account?', style: LF.sub22),
        content: const Text(
            'Si cancellano dal server profilo, amici, backup e link dell’isola. Gli amici non ti vedono più. '
            'Su questo telefono l’isola e i giorni restano.',
            style: LF.body15),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annulla')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFC11B15)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Elimina'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      final done = await cloud.deleteAccount(m);
      if (done) await FriendsHub.instance.clear();
      if (mounted) _say(done ? 'Account eliminato.' : 'Non riuscito. Riprova tra poco.');
    });
  }

  Future<void> _pin() async {
    final ok = await WidgetSync.requestPin();
    if (mounted) _say(ok ? 'Se il telefono chiede conferma, tocca Aggiungi.' : 'Aggiungilo dalla Home: tieni premuto, Widget, LiveFitness.');
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final android = Theme.of(context).platform == TargetPlatform.android;
    final account = cloud.hasAccount;
    return Scaffold(
      appBar: AppBar(title: const Text('Impostazioni')),
      body: AbsorbPointer(
        absorbing: busy,
        child: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 32), children: [
          if (busy) const LinearProgressIndicator(),
          const _Head('Backup'),
          Text(
              m.backupOn
                  ? 'Attivo. Isola, giorni e amici sono salvati. Per un telefono nuovo serve il codice di ripristino.'
                  : 'Salva isola, giorni e amici, per ritrovarli su un telefono nuovo.',
              style: LF.body15),
          const SizedBox(height: 10),
          if (!m.backupOn) InkButton('Attiva il backup', onPressed: () => _backup(m)),
          if (m.backupOn) InkOutlineButton('Nuovo codice di ripristino', onPressed: () => _backup(m)),
          const SizedBox(height: 8),
          InkOutlineButton('Ripristina da un codice', onPressed: () => _restore(m)),
          const _Head('Widget'),
          const Text('Bruno, i giorni e quanto manca a oggi, senza aprire l’app.', style: LF.body15),
          const SizedBox(height: 10),
          if (android)
            InkOutlineButton('Aggiungi il widget', onPressed: _pin)
          else
            const Text(
              'Home: tieni premuto su uno spazio vuoto, tocca Modifica, poi Aggiungi widget, cerca LiveFitness.\n'
              'Schermata di blocco: tieni premuto, Personalizza, poi tocca lo spazio sotto l’ora.\n'
              'In palestra il conteggio compare da solo sulla schermata di blocco.',
              style: LF.note13,
            ),
          const _Head('La tua isola'),
          const Text('Un link per farla vedere a chiunque, anche senza app. Si guarda soltanto.', style: LF.body15),
          const SizedBox(height: 10),
          InkOutlineButton('Condividi un link', onPressed: () => _share(m)),
          const _Head('Permessi'),
          const Text('Posizione “Sempre” e Movimento servono per contare palestra, bici e passi. '
              'La posizione non lascia mai il telefono.', style: LF.body15),
          const SizedBox(height: 10),
          InkOutlineButton('Apri le impostazioni del telefono', onPressed: Permissions.openSettings),
          if (account) ...[
            const _Head('Account'),
            Text(m.personName.isEmpty ? 'Account anonimo.' : 'Account anonimo · per gli amici sei ${m.personName}.',
                style: LF.body15),
            const SizedBox(height: 10),
            InkOutlineButton('Elimina l’account', onPressed: () => _delete(m)),
          ],
        ]),
      ),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 8),
        child: Text(text, style: LF.sub22),
      );
}
