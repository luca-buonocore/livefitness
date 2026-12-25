import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/activity.dart';
import '../state/app_model.dart';
import 'background.dart';
import 'cloud.dart';
import 'friends_hub.dart';
import 'health_steps.dart';
import 'notify.dart';
import 'store.dart';
import 'widget_sync.dart';

/// Keeps the app in step with the real clock and with what the tracker
/// saved: at start, when the app comes back to the front, and every 30
/// seconds while it is open.
class AppSync with WidgetsBindingObserver {
  AppSync(this.model);
  final AppModel model;

  SensorStore? _store;
  Timer? _timer;
  bool _running = false;

  Future<void> start() async {
    _store = await SensorStore.open();
    WidgetsBinding.instance.addObserver(this);
    await Notify.instance.init();
    await HealthSteps.instance.check();
    await FriendsHub.instance.start(model);
    if (model.onboarded) await Background.instance.start();
    await run();
    _tick();
  }

  void _tick() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => run());
  }

  /// After the onboarding: start counting.
  Future<void> startTracking() async {
    Cloud.instance.log('onboarding_done');
    await Background.instance.start();
    await run();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _tick();
      run();
    } else if (state == AppLifecycleState.paused) {
      // in background the tracker keeps counting; the UI waits for resume
      _timer?.cancel();
    }
  }

  Future<void> run() async {
    final store = _store;
    if (store == null || _running) return;
    _running = true;
    try {
      await store.reload();
      await Cloud.instance.syncTime();
      final now = Cloud.instance.now();
      final key = dayKey(now);
      final daysBefore = model.totalDays;
      final h = await HealthSteps.instance.today(now: now);
      if (h != null) await store.saveReading(DayReading(key, steps: h));
      final all = store.readings();
      final wasCounted = model.todayCounted && model.todayKey == key;
      model.syncClock(now: now, readingFor: (d) => all[d]);
      model.backfillDays(all);

      // the app is open and already celebrates: no "giornata fatta" push later
      final r = all[key];
      if (model.todayCounted && r != null && !r.notifiedDone) {
        r.notifiedDone = true;
        await store.saveReading(r);
      }
      if (model.onboarded) {
        if (model.todayCounted) {
          await Notify.instance.cancelReminder();
        } else {
          await Notify.instance.scheduleReminder(fmtInt(model.stepsMissing), now: now);
        }
        await Notify.instance.scheduleDrama(model.idleProjection(), now: now);
      }
      if (!wasCounted || model.todayCounted) await WidgetSync.update(model);
      if (model.totalDays > daysBefore) Cloud.instance.log('day_active', {'day': model.totalDays, 'streak': model.streak});
      await Cloud.instance.publish(model);
      FriendsHub.instance.tick();
    } catch (e) {
      debugPrint('sync: $e');
    } finally {
      _running = false;
    }
  }
}
