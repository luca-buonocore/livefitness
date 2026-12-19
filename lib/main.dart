import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'screens/island_screen.dart';
import 'screens/onboarding.dart';
import 'screens/reward_flow.dart';
import 'screens/today.dart';
import 'services/cloud.dart';
import 'services/sync.dart';
import 'state/app_model.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Cloud.instance.init();
  final model = await AppModel.load();
  model.clock = Cloud.instance.now; // server time once known
  AppModel.onEvent = Cloud.instance.log;
  final sync = AppSync(model);
  runApp(LiveFitnessApp(model: model, sync: sync));
  await sync.start();
}

final navigatorKey = GlobalKey<NavigatorState>();

class LiveFitnessApp extends StatelessWidget {
  const LiveFitnessApp({super.key, required this.model, required this.sync});
  final AppModel model;
  final AppSync sync;

  @override
  Widget build(BuildContext context) => AppScope(
        model: model,
        child: MaterialApp(
          title: 'LiveFitness',
          debugShowCheckedModeBanner: false,
          theme: LF.theme(),
          navigatorKey: navigatorKey,
          home: _Root(sync: sync),
          builder: (context, child) => _Overlays(child: child!),
        ),
      );
}

class _Root extends StatelessWidget {
  const _Root({required this.sync});
  final AppSync sync;
  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    return m.onboarded ? const TodayScreen() : OnboardingScreen(onDone: sync.startTracking);
  }
}

/// Above every route: the reward flow, which covers the whole app.
class _Overlays extends StatelessWidget {
  const _Overlays({required this.child});
  final Widget child;

  void _finishReward() {
    final nav = navigatorKey.currentState!;
    nav.popUntil((r) => r.isFirst);
    nav.push(MaterialPageRoute<void>(builder: (_) => const IslandScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final m = AppScope.of(context);
    final covered = m.onboarded && m.inReward;
    return Stack(children: [
      // While the reward flow is up, the screen under it is out of reach:
      // no taps, no focus, nothing for screen readers.
      ExcludeFocus(
        excluding: covered,
        child: ExcludeSemantics(excluding: covered, child: IgnorePointer(ignoring: covered, child: child)),
      ),
      if (covered) Positioned.fill(child: RewardFlow(onFinished: _finishReward)),
    ]);
  }
}
