import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:live_activities/live_activities.dart';

import '../core/economy.dart';
import 'widget_sync.dart';

/// iOS: a Live Activity on the lock screen and in the Dynamic Island while
/// you are in a gym. Android shows the same in the tracker's ongoing
/// notification.
class GymLive {
  GymLive._();
  static final instance = GymLive._();

  final _plugin = LiveActivities();
  bool _ready = false;
  String? _id;
  String _last = '';

  Future<bool> _init() async {
    if (!Platform.isIOS) return false;
    if (_ready) return true;
    try {
      await _plugin.init(appGroupId: await WidgetSync.resolveGroup(), requestAndroidNotificationPermission: false);
      _ready = await _plugin.areActivitiesEnabled();
    } catch (e) {
      debugPrint('live activity: $e');
    }
    return _ready;
  }

  /// [minutes] of this visit; [done] once the day is done.
  Future<void> show({required String gym, required int minutes, required bool done}) async {
    if (!await _init()) return;
    final data = <String, dynamic>{
      'gym': gym,
      'minutes': minutes,
      'goal': gymGoalMin,
      'done': done,
      'line': done ? 'Giornata fatta.' : 'Ancora ${gymGoalMin - minutes} min.',
    };
    final key = '$gym-$minutes-$done';
    if (key == _last) return;
    _last = key;
    try {
      _id ??= await _plugin.createActivity('gym', data, iOSEnableRemoteUpdates: false, removeWhenAppIsKilled: false);
      if (_id != null) await _plugin.updateActivity(_id!, data);
    } catch (e) {
      debugPrint('live activity: $e');
    }
  }

  Future<void> end() async {
    if (_id == null) return;
    try {
      await _plugin.endActivity(_id!);
    } catch (e) {
      debugPrint('live activity: $e');
    }
    _id = null;
    _last = '';
  }
}
