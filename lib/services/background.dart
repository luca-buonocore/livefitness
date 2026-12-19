import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import 'notify.dart';
import 'store.dart';
import 'tracker.dart';

/// Keeps the tracker running when the app is closed.
///
/// Android: a foreground service with a fixed notification, which also
/// shows the minutes in the gym as they pass.
/// iOS: the tracker runs in the app; the "always" location permission
/// lets iOS keep it awake in the background.
class Background {
  Background._();
  static final instance = Background._();

  Tracker? _iosTracker;
  Timer? _iosTimer;

  Future<void> start() async {
    if (Platform.isAndroid) {
      FlutterForegroundTask.init(
        androidNotificationOptions: AndroidNotificationOptions(
          channelId: 'tracker',
          channelName: 'Giornata in corso',
          channelDescription: 'Passi, palestra e bici di oggi',
          onlyAlertOnce: true,
        ),
        iosNotificationOptions: const IOSNotificationOptions(showNotification: false),
        foregroundTaskOptions: ForegroundTaskOptions(
          eventAction: ForegroundTaskEventAction.repeat(60000),
          autoRunOnBoot: true,
          autoRunOnMyPackageReplaced: true,
          allowWakeLock: true,
        ),
      );
      if (await FlutterForegroundTask.isRunningService) return;
      final r = await FlutterForegroundTask.startService(
        serviceId: 400,
        serviceTypes: [ForegroundServiceTypes.location, ForegroundServiceTypes.health],
        notificationTitle: 'LiveFitness',
        notificationText: 'Conto passi, palestra e bici di oggi.',
        notificationIcon: const NotificationIcon(metaDataName: 'com.live.livefitness.service.ICON'),
        callback: startTrackerService,
      );
      if (r is ServiceRequestFailure) debugPrint('service: ${r.error}');
    } else if (Platform.isIOS) {
      if (_iosTracker != null) return;
      _iosTracker = Tracker(await SensorStore.open());
      await _iosTracker!.start();
      _iosTimer = Timer.periodic(const Duration(minutes: 1), (_) => _iosTracker?.tick());
    }
  }

  Future<void> stop() async {
    if (Platform.isAndroid) {
      await FlutterForegroundTask.stopService();
    } else {
      _iosTimer?.cancel();
      await _iosTracker?.stop();
      _iosTracker = null;
    }
  }
}

/// Entry point of the Android service isolate.
@pragma('vm:entry-point')
void startTrackerService() {
  FlutterForegroundTask.setTaskHandler(_TrackerHandler());
}

class _TrackerHandler extends TaskHandler {
  Tracker? _tracker;
  String _last = '';

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    await Notify.instance.init();
    _tracker = Tracker(await SensorStore.open(), onStatus: (text) {
      if (text == _last) return;
      _last = text;
      FlutterForegroundTask.updateService(notificationText: text);
    });
    await _tracker!.start();
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    _tracker?.tick();
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _tracker?.stop();
  }
}
