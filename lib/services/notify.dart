import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/economy.dart';
import '../state/bruno_lines.dart';

/// Local notifications. Works in the main isolate and in the Android
/// background service. All texts here are Bruno's: he may use "!".
class Notify {
  Notify._();
  static final instance = Notify._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _idDone = 1;
  static const _idGym = 2;
  static const _idReminder = 10;
  static const _idDramaBase = 20; // 20..27: up to 2 a day for 4 days

  static const _chDay = AndroidNotificationDetails('giornata', 'Giornata',
      channelDescription: 'Giornata fatta, traguardi e forzieri', importance: Importance.high, priority: Priority.high);
  static const _chGym = AndroidNotificationDetails('palestra', 'Palestra',
      channelDescription: 'Ingresso in palestra', importance: Importance.defaultImportance);
  static const _chBruno = AndroidNotificationDetails('bruno', 'Bruno',
      channelDescription: 'Promemoria delle 20 e messaggi di Bruno', importance: Importance.defaultImportance);
  static const _chFriends = AndroidNotificationDetails('amici', 'Amici',
      channelDescription: 'Richieste di tornare e amici che riprendono', importance: Importance.high, priority: Priority.high);
  static const _ios = DarwinNotificationDetails();

  Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (e) {
      debugPrint('timezone: $e');
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_live'),
        iOS: DarwinInitializationSettings(
            requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
    );
    // the channel the server's pushes arrive on, also with the app closed
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(const AndroidNotificationChannel('amici', 'Amici',
            description: 'Richieste di tornare e amici che riprendono', importance: Importance.high));
    _ready = true;
  }

  /// Asks the system permission (Android 13+, iOS).
  Future<bool> requestPermission() async {
    await init();
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
    final a = await android?.requestNotificationsPermission();
    final i = await ios?.requestPermissions(alert: true, badge: true, sound: true);
    return (a ?? true) && (i ?? true);
  }

  /// The day just became active. [day] is the new total.
  Future<void> dayDone(int day) async {
    await init();
    final extra = [
      if (isMilestone(day)) 'Traguardo: +${milestoneBonus(day)} piastre!',
      if (hasChest(day)) 'C’è un forziere da aprire!',
      if (wonderUnlockedOn(day) != null) 'Nuova meraviglia in negozio!',
    ].join(' ');
    await _plugin.show(
      id: _idDone,
      title: 'Giornata fatta! $day giorni di allenamento!',
      body: extra.isEmpty ? 'Apri l’isola: c’è il pezzo di oggi!' : extra,
      notificationDetails: const NotificationDetails(android: _chDay, iOS: _ios),
    );
    await cancelReminder();
    await cancelDrama();
  }

  /// A push from the server received while the app is open.
  Future<void> friend(String title, String body) async {
    await init();
    await _plugin.show(
      id: 40 + (DateTime.now().millisecondsSinceEpoch ~/ 1000) % 20,
      title: title,
      body: body,
      notificationDetails: const NotificationDetails(android: _chFriends, iOS: _ios),
    );
  }

  Future<void> gymEntered(String name) async {
    await init();
    await _plugin.show(
      id: _idGym,
      title: name.isEmpty || name == 'Palestra' ? 'Palestra rilevata!' : '$name: ti ho visto entrare!',
      body: 'Restaci $gymGoalMin minuti e la giornata è fatta!',
      notificationDetails: const NotificationDetails(android: _chGym, iOS: _ios),
    );
  }

  /// The 20:00 reminder of today, with what is still missing. Called again
  /// whenever the steps change, so the number stays true.
  Future<void> scheduleReminder(String missingSteps, {DateTime? now}) async {
    await init();
    final n = tz.TZDateTime.from(now ?? DateTime.now(), tz.local);
    final at = tz.TZDateTime(tz.local, n.year, n.month, n.day, 20);
    if (!at.isAfter(n)) return;
    await _plugin.zonedSchedule(
      id: _idReminder,
      scheduledDate: at,
      title: 'Bruno',
      body: 'Mancano $missingSteps passi e l’isola aspetta il pezzo di oggi! Non lasciarmi solo!',
      notificationDetails: const NotificationDetails(android: _chBruno, iOS: _ios),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
  }

  Future<void> cancelReminder() async => _plugin.cancel(id: _idReminder);

  /// Drama after two or more days stopped, at most two a day.
  /// [idleByDay] holds, for today and the next days, how many days the
  /// user will have been stopped if nothing changes.
  Future<void> scheduleDrama(List<int> idleByDay, {DateTime? now}) async {
    await init();
    await cancelDrama();
    final n = tz.TZDateTime.from(now ?? DateTime.now(), tz.local);
    for (var d = 0; d < idleByDay.length && d < 4; d++) {
      final idle = idleByDay[d];
      if (idle < 2) continue;
      for (final (slot, hour, minute) in [(0, 12, 40), (1, 18, 20)]) {
        final at = tz.TZDateTime(tz.local, n.year, n.month, n.day + d, hour, minute);
        if (!at.isAfter(n)) continue;
        await _plugin.zonedSchedule(
          id: _idDramaBase + d * 2 + slot,
          scheduledDate: at,
          title: 'Bruno',
          body: brunoDramaPush(idle, slot),
          notificationDetails: const NotificationDetails(android: _chBruno, iOS: _ios),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    }
  }

  Future<void> cancelDrama() async {
    for (var i = 0; i < 8; i++) {
      await _plugin.cancel(id: _idDramaBase + i);
    }
  }
}
