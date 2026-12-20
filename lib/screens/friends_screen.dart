import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../art/bruno.dart';
import '../core/theme.dart';
import '../services/friends_hub.dart';
import '../state/app_model.dart';
import '../state/friends.dart';
import 'island_screen.dart';

/// Amici tab: invite, add by code, the list, visit an island.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});
  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  /// The name friends see, asked once.
  Future<bool> _askName(AppModel m) async {
    if (m.personName.isNotEmpty) return true;
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Come ti chiami?', style: LF.sub22),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Lo vedono solo i tuoi amici, accanto alla tua isola.', style: LF.note13),
          const SizedBox(height: 12),
          TextField(controller: c, autofocus: true, maxLength: 20, textCapitalization: TextCapitalization.words),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annulla')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Continua')),
        ],
      ),
    );
    if (ok != true || c.text.trim().isEmpty) return false;
    m.setPersonName(c.text);
    return true;
  }

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _invite(AppModel m) async {
    if (!await _askName(m)) return;
    final hub = FriendsHub.instance;
    final code = await hub.myCode();
    if (!mounted) return;
    if (code == null) return _say('Serve la connessione a internet.');
    await SharePlus.instance.share(ShareParams(text: hub.inviteText(code)));
  }

  Future<void> _addByCode(AppModel m) async {
    if (!await _askName(m)) return;
    if (!mounted) return;
    final c = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Codice di un amico', style: LF.sub22),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 7,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'ABC234', counterText: ''),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annulla')),
          TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Aggiungi')),
        ],
      ),
    );
    if (code == null) return;
    final err = await FriendsHub.instance.add(code);
    if (!mounted) return;
    _say(err ?? 'Aggiunto. La sua isola è nella lista.');
  }

  Future<void> _manage(Friend f, String action) async {
    final block = action == 'block';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(block ? 'Bloccare ${f.name}?' : 'Togliere ${f.name}?', style: LF.sub22),
        content: Text(
            block
                ? 'Sparisce dalla lista e non può più aggiungerti con il tuo codice. Non riceve nessun avviso.'
                : 'Sparisce dalla lista, e tu dalla sua. Potete aggiungervi di nuovo con il codice.',
            style: LF.body15),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annulla')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(block ? 'Blocca' : 'Togli')),
        ],
      ),
    );
    if (ok != true) return;
    final done = await FriendsHub.instance.remove(f, block: block);
    if (mounted && !done) _say('Non riuscito. Riprova tra poco.');
  }

  void _visit(Friend f) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => IslandScreen(visitOnly: f)));

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    return Scaffold(
      backgroundColor: LF.white,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: FriendsHub.instance,
          builder: (context, _) {
            final list = FriendsHub.instance.friends;
            return ListView(padding: const EdgeInsets.fromLTRB(24, 20, 24, 32), children: [
              const Text('Amici', style: LF.title34),
              const Barra(),
              const SizedBox(height: 14),
              const Text('Nessuna classifica. Passi a trovarli, e a chi si è fermato puoi chiedere di tornare.',
                  style: LF.body15),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: InkButton('Invita', onPressed: () => _invite(m))),
                const SizedBox(width: 8),
                Expanded(child: InkOutlineButton('Ho un codice', onPressed: () => _addByCode(m))),
              ]),
              if (m.inviteCode.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('Il tuo codice: ${m.inviteCode}', style: LF.note13.copyWith(color: LF.ink)),
              ],
              const SizedBox(height: 16),
              const Divider(height: 2, thickness: 2, color: LF.ink),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Text('Ancora nessuno. Manda il tuo codice: chi lo inserisce compare qui, e tu da lui.',
                      style: LF.body15),
                ),
              for (final f in list)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: LF.line))),
                  child: Row(children: [
                    Bruno(
                        pose: f.stopped ? BrunoPose.esausto : BrunoPose.felice,
                        fade: f.status == FriendStatus.idle ? .6 : f.stopped ? .9 : 0,
                        size: 52),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(f.title, style: const TextStyle(fontFamily: LF.font, fontSize: 16, fontWeight: FontWeight.w800)),
                        Text(f.line, style: LF.note13),
                      ]),
                    ),
                    InkOutlineButton('Visita', height: 40, onPressed: () => _visit(f)),
                    PopupMenuButton<String>(
                      tooltip: 'Altro',
                      onSelected: (a) => _manage(f, a),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'remove', child: Text('Togli dagli amici')),
                        PopupMenuItem(value: 'block', child: Text('Blocca')),
                      ],
                    ),
                  ]),
                ),
            ]);
          },
        ),
      ),
    );
  }
}
