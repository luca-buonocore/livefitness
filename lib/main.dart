import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'screens/island_screen.dart';
import 'screens/onboarding.dart';
import 'screens/reward_flow.dart';
import 'screens/today.dart';
import 'state/app_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final model = await AppModel.load();
  runApp(LiveFitnessApp(model: model));
}

final navigatorKey = GlobalKey<NavigatorState>();

class LiveFitnessApp extends StatelessWidget {
  const LiveFitnessApp({super.key, required this.model});
  final AppModel model;

  @override
  Widget build(BuildContext context) => AppScope(
        model: model,
        child: MaterialApp(
          title: 'LiveFitness',
          debugShowCheckedModeBanner: false,
          theme: LF.theme(),
          navigatorKey: navigatorKey,
          home: const _Root(),
          builder: (context, child) => _Overlays(child: child!),
        ),
      );
}

class _Root extends StatelessWidget {
  const _Root();
  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    return m.onboarded ? const TodayScreen() : const OnboardingScreen();
  }
}

/// Above every route: the simulated push banner and the reward flow.
class _Overlays extends StatefulWidget {
  const _Overlays({required this.child});
  final Widget child;
  @override
  State<_Overlays> createState() => _OverlaysState();
}

class _OverlaysState extends State<_Overlays> {
  bool _wasOnboarded = true;

  void _finishReward() {
    final nav = navigatorKey.currentState!;
    nav.popUntil((r) => r.isFirst);
    nav.push(MaterialPageRoute<void>(builder: (_) => const IslandScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    if (_wasOnboarded && !m.onboarded) {
      // after "Ricomincia", back to the first route
      WidgetsBinding.instance.addPostFrameCallback((_) => navigatorKey.currentState?.popUntil((r) => r.isFirst));
    }
    _wasOnboarded = m.onboarded;
    final top = MediaQuery.paddingOf(context).top;
    final covered = m.onboarded && m.inReward;
    return Stack(children: [
      // While the reward flow is up, the screen under it is out of reach:
      // no taps, no focus, nothing for screen readers.
      ExcludeFocus(
        excluding: covered,
        child: ExcludeSemantics(excluding: covered, child: IgnorePointer(ignoring: covered, child: widget.child)),
      ),
      if (covered) Positioned.fill(child: RewardFlow(onFinished: _finishReward)),
      if (m.onboarded && !m.inReward && m.banner != null)
        Positioned(left: 10, right: 10, top: top + 8, child: _Banner(text: m.banner!, onTap: m.dismissBanner)),
    ]);
  }
}

/// Simulated push notification from Bruno.
class _Banner extends StatelessWidget {
  const _Banner({required this.text, required this.onTap});
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xF7FAFAFA),
        elevation: 6,
        shadowColor: const Color(0x55000000),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 36,
                height: 36,
                color: LF.ink,
                alignment: Alignment.center,
                child: const SizedBox(width: 10, height: 10, child: ColoredBox(color: LF.greenLight)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [
                    Expanded(
                        child: Text('Bruno · LiveFitness',
                            style: TextStyle(fontFamily: LF.font, fontSize: 13, fontWeight: FontWeight.w700))),
                    Text('ora',
                        style: TextStyle(fontFamily: LF.font, fontSize: 13, fontWeight: FontWeight.w500, color: LF.grey)),
                  ]),
                  const SizedBox(height: 2),
                  Text(text, style: LF.body15.copyWith(height: 1.35)),
                ]),
              ),
            ]),
          ),
        ),
      );
}
