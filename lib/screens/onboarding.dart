import 'package:material_ui/material_ui.dart';

import '../art/bruno.dart';
import '../core/theme.dart';
import '../state/app_model.dart';

/// Two steps: welcome, then the one required permission (location "Always").
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int step = 0;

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
                onPressed: m.locationAlways ? m.finishOnboarding : null,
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
          Center(child: Bruno(pose: BrunoPose.felice, size: 200)),
          SizedBox(height: 18),
          Bubble('Ciao! Sono Bruno. Tu muoviti, al resto penso io!', style: TextStyle(
              fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w700, height: 1.4, color: LF.ink)),
          SizedBox(height: 22),
          Text('Muoviti ogni giorno. Il telefono verifica da solo.', style: LF.title34),
          Barra(top: 12),
          SizedBox(height: 14),
          Text(
            'Oltre 5.000 passi, 40 min in una palestra qualunque o 20 min in bici. '
            'Niente da configurare, niente da inserire a mano.',
            style: TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w500, height: 1.5, color: LF.grey),
          ),
        ]),
      );
}

class _Permission extends StatelessWidget {
  const _Permission({required this.model});
  final AppModel model;

  Future<void> _askLocation(BuildContext context) async {
    // Simulated system dialog: only "Sempre" lets the gym be detected.
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Consentire a LiveFitness di usare la tua posizione?',
            style: TextStyle(fontFamily: LF.font, fontSize: 17, fontWeight: FontWeight.w800, height: 1.3)),
        content: const Text('Simulazione del dialogo di sistema.', style: LF.body15),
        actionsAlignment: MainAxisAlignment.start,
        actionsOverflowDirection: VerticalDirection.down,
        actions: [
          for (final (k, l) in const [
            ('always', 'Consenti sempre'),
            ('using', 'Consenti mentre usi l’app'),
            ('no', 'Non consentire'),
          ])
            SizedBox(
              width: double.infinity,
              child: TextButton(
                style: TextButton.styleFrom(foregroundColor: LF.greenDark, alignment: Alignment.centerLeft),
                onPressed: () => Navigator.pop(ctx, k),
                child: Text(l),
              ),
            ),
        ],
      ),
    );
    if (choice == null) return;
    model.grantLocation(choice == 'always');
  }

  @override
  Widget build(BuildContext context) {
    final askedNotAlways = !model.locationAlways;
    return SingleChildScrollView(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('PASSO 2 DI 2', style: LF.note13),
        const SizedBox(height: 10),
        const Text('Un solo permesso, con il suo motivo', style: LF.title28),
        const Barra(top: 12),
        const SizedBox(height: 20),
        _PermCard(
          title: 'Posizione: Sempre',
          tag: 'NECESSARIO',
          text: 'Serve per riconoscere quando sei in palestra, una qualunque, e quando vai in bici. '
              'Senza “Sempre” la palestra non si rileva con il telefono in tasca.',
          granted: model.locationAlways,
          label: 'Consenti sempre',
          onTap: () => _askLocation(context),
        ),
        const SizedBox(height: 12),
        _PermCard(
          title: 'Movimento e fitness',
          tag: 'FACOLTATIVO',
          text: 'Conta i passi in modo più preciso. I dati restano sul telefono.',
          granted: model.motionAllowed,
          label: 'Consenti',
          onTap: model.grantMotion,
        ),
        if (askedNotAlways) ...[
          const SizedBox(height: 14),
          const Text('Per continuare serve la posizione “Sempre”. Nient’altro da configurare.', style: LF.note13),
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
