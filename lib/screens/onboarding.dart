import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../art/bruno.dart';
import '../art/live_bruno.dart';
import '../core/theme.dart';
import '../services/permissions.dart';
import '../state/app_model.dart';

/// Two steps: welcome, then the permissions. Location "Always" and motion
/// are required; Health and notifications are optional.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.onDone});
  final Future<void> Function() onDone;
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int step = 0;

  Future<void> _finish(AppModel m) async {
    m.finishOnboarding();
    await widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              for (var i = 0; i < 2; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(child: SizedBox(height: 6, child: ColoredBox(color: i <= step ? LF.green : LF.line))),
              ],
            ]),
            const SizedBox(height: 24),
            Expanded(child: step == 0 ? const _Welcome() : _Permission(model: m)),
            if (step == 0)
              FilledButton(onPressed: () => setState(() => step = 1), child: const Text('Inizia'))
            else
              FilledButton(
                onPressed: m.locationAlways && m.motionAllowed ? () => _finish(m) : null,
                child: const Text('Continua'),
              ),
          ]),
        ),
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome();
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: const [
          SizedBox(height: 8),
          Center(child: LiveBruno(pose: BrunoPose.felice, size: 200)),
          SizedBox(height: 18),
          Bubble('Ciao! Sono Bruno. Tu muoviti, al resto penso io!', style: TextStyle(
              fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w700, height: 1.4, color: LF.ink)),
          SizedBox(height: 22),
          Text('Muoviti ogni giorno. Il telefono verifica da solo.', style: LF.title34),
          Barra(top: 12),
          SizedBox(height: 14),
          Text(
            '7.000 passi, 40 min in una palestra qualunque o 20 min in bici. '
            'Niente da configurare, niente da inserire a mano.',
            style: TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w500, height: 1.5, color: LF.grey),
          ),
        ]),
      );
}

class _Permission extends StatefulWidget {
  const _Permission({required this.model});
  final AppModel model;
  @override
  State<_Permission> createState() => _PermissionState();
}

class _PermissionState extends State<_Permission> with WidgetsBindingObserver {
  Grant location = Grant.denied;
  Grant motion = Grant.denied;
  bool health = false;
  bool notifications = false;

  AppModel get model => widget.model;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from the settings page: read the permissions again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final l = await Permissions.locationAlways();
    final mo = await Permissions.motion();
    final n = await Permissions.notifications();
    if (!mounted) return;
    setState(() {
      location = l;
      motion = mo;
      notifications = n == Grant.granted;
    });
    model.grantLocation(l == Grant.granted);
    if (mo == Grant.granted) model.grantMotion();
  }

  Future<void> _askLocation() async {
    if (location == Grant.blocked) {
      await Permissions.openSettings();
      return;
    }
    location = await Permissions.requestLocationAlways();
    await _refresh();
  }

  Future<void> _askMotion() async {
    if (motion == Grant.blocked) {
      await Permissions.openSettings();
      return;
    }
    motion = await Permissions.requestMotion();
    await _refresh();
  }

  Future<void> _askHealth() async {
    final ok = await Permissions.requestHealth();
    if (mounted) setState(() => health = ok);
  }

  Future<void> _askNotifications() async {
    final ok = await Permissions.requestNotifications();
    if (mounted) setState(() => notifications = ok);
  }

  @override
  Widget build(BuildContext context) {
    final blocked = location == Grant.blocked || motion == Grant.blocked;
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('PASSO 2 DI 2', style: LF.note13),
        const SizedBox(height: 10),
        const Text('Due permessi, con il loro motivo', style: LF.title28),
        const Barra(top: 12),
        const SizedBox(height: 20),
        _PermCard(
          title: 'Posizione: Sempre',
          tag: 'NECESSARIO',
          text: 'Serve per riconoscere quando sei in palestra, una qualunque, e quando vai in bici. '
              'Senza “Sempre” la palestra non si rileva con il telefono in tasca. '
              'La posizione non lascia mai il telefono.',
          granted: location == Grant.granted,
          label: location == Grant.blocked ? 'Apri Impostazioni' : 'Consenti sempre',
          onTap: _askLocation,
        ),
        const SizedBox(height: 12),
        _PermCard(
          title: 'Movimento e fitness',
          tag: 'NECESSARIO',
          text: 'Conta i passi e riconosce quando sei in bici.',
          granted: motion == Grant.granted,
          label: motion == Grant.blocked ? 'Apri Impostazioni' : 'Consenti',
          onTap: _askMotion,
        ),
        const SizedBox(height: 12),
        _PermCard(
          title: Platform.isIOS ? 'Salute' : 'Health Connect',
          tag: 'FACOLTATIVO',
          text: 'Legge i passi già contati, anche da un orologio. Senza, l’app li conta con il sensore del telefono.',
          granted: health,
          label: 'Consenti',
          onTap: _askHealth,
        ),
        const SizedBox(height: 12),
        _PermCard(
          title: 'Notifiche',
          tag: 'FACOLTATIVO',
          text: 'Giornata fatta, ingresso in palestra e il promemoria delle 20 se manca ancora qualcosa.',
          granted: notifications,
          label: 'Consenti',
          onTap: _askNotifications,
        ),
        if (blocked) ...[
          const SizedBox(height: 14),
          const Text(
              'Un permesso necessario è stato negato. Si concede dalle Impostazioni del telefono: '
              'Posizione su “Sempre”, Movimento attivo. Poi torna qui.',
              style: LF.note13),
        ] else if (!model.locationAlways || !model.motionAllowed) ...[
          const SizedBox(height: 14),
          const Text('Per continuare servono la posizione “Sempre” e il movimento. Nient’altro da configurare.',
              style: LF.note13),
        ],
      ]),
    );
  }
}

class _PermCard extends StatelessWidget {
  const _PermCard({
    required this.title,
    required this.tag,
    required this.text,
    required this.granted,
    required this.label,
    required this.onTap,
  });
  final String title, tag, text, label;
  final bool granted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(border: Border.all(color: LF.line)),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(
                child: Text(title,
                    style: const TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w800))),
            Text(tag, style: LF.note13),
          ]),
          const SizedBox(height: 8),
          Text(text, style: LF.body15.copyWith(color: LF.grey)),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: granted ? null : onTap,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              disabledBackgroundColor: LF.paper,
              disabledForegroundColor: LF.greenDark,
              textStyle: const TextStyle(fontFamily: LF.font, fontSize: 15, fontWeight: FontWeight.w700),
            ),
            child: Text(granted ? 'Consentito' : label),
          ),
        ]),
      );
}
