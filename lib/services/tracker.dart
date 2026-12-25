import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_activity_recognition/flutter_activity_recognition.dart' as ar;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:pedometer/pedometer.dart';

import '../core/activity.dart';
import '../core/economy.dart';
import 'gym_live.dart';
import 'notify.dart';
import 'store.dart';

/// Reads the sensors and writes the reading of the day. On Android it runs
/// inside the foreground service; on iOS in the app itself, kept alive in
/// the background by the "always" location permission.
class Tracker {
  Tracker(this.store, {this.onStatus});

  final SensorStore store;

  /// A short status for the ongoing notification ("In palestra: 12 di 40 min").
  final void Function(String text)? onStatus;

  late GymTracker _gym;
  late BikeTracker _bike;
  late StepCounterBaseline _steps;
  Set<String> _seenGyms = {};
  String _gymName = '';
  Motion _motion = Motion.unknown;
  int _lastReminderSteps = -1;
  bool _querying = false;

  final _subs = <StreamSubscription<dynamic>>[];

  Future<void> start() async {
    await store.reload();
    final j = store.trackerState();
    _gym = j['gym'] is Map ? GymTracker.fromJson(Map<String, dynamic>.from(j['gym'] as Map)) : GymTracker();
    _bike = j['bike'] is Map ? BikeTracker.fromJson(Map<String, dynamic>.from(j['bike'] as Map)) : BikeTracker();
    _steps = j['steps'] is Map
        ? StepCounterBaseline.fromJson(Map<String, dynamic>.from(j['steps'] as Map))
        : StepCounterBaseline();
    _seenGyms = {...(j['seen'] as List? ?? const []).cast<String>()};

    _subs.add(Geolocator.getPositionStream(locationSettings: _locationSettings()).listen(_onPosition,
        onError: (Object e) => debugPrint('location: $e')));
    _subs.add(Pedometer.stepCountStream.listen(_onStepCount, onError: (Object e) => debugPrint('pedometer: $e')));
    try {
      _subs.add(ar.FlutterActivityRecognition.instance.activityStream
          .listen(_onActivity, onError: (Object e) => debugPrint('activity: $e')));
    } catch (e) {
      debugPrint('activity: $e');
    }
  }

  Future<void> stop() async {
    for (final s in _subs) {
      await s.cancel();
    }
    _subs.clear();
  }

  /// Called every minute by the service: closes a gym visit even when no
  /// new fix arrives, and keeps the status fresh.
  Future<void> tick() async {
    final now = DateTime.now();
    // no new position since the last one: the phone has not moved, still
    // in the gym (leaving sends positions, and those decide)
    _gym.onStill(now);
    await _publish(now);
  }

  LocationSettings _locationSettings() {
    if (Platform.isAndroid) {
      return AndroidSettings(
          accuracy: LocationAccuracy.high, distanceFilter: 0, intervalDuration: const Duration(seconds: 30));
    }
    if (Platform.isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 15,
        activityType: ActivityType.fitness,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: false,
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10);
  }

  Future<void> _onPosition(Position p) async {
    final now = p.timestamp.toLocal();
    final gyms = await _gymsNear(p.latitude, p.longitude);
    final here = gymAt(p.latitude, p.longitude, p.accuracy, gyms);
    final ev = _gym.onFix(now, here);
    if (here != null) _gymName = here.name;
    if (ev == GymEvent.entered && here != null) {
      _seenGyms.add(here.id);
      final r = store.reading(dayKey(now));
      if (r == null || !r.active) await Notify.instance.gymEntered(here.name);
    }
    final speed = p.speed.isFinite && p.speed >= 0 ? p.speed : 0.0;
    _bike.onFix(now, speed, _motion);
    await _publish(now);
  }

  void _onStepCount(StepCount e) {
    final now = DateTime.now();
    _steps.update(now, e.steps);
    unawaited(_publish(now));
  }

  void _onActivity(ar.Activity a) {
    _motion = switch (a.type) {
      ar.ActivityType.ON_BICYCLE => Motion.cycling,
      ar.ActivityType.IN_VEHICLE => Motion.vehicle,
      ar.ActivityType.WALKING => Motion.walking,
      ar.ActivityType.RUNNING => Motion.running,
      ar.ActivityType.STILL => Motion.still,
      _ => Motion.unknown,
    };
  }

  /// Gyms around, from the cache or from OpenStreetMap when the user moved
  /// more than 800 m from the last query or the cache is a week old.
  Future<List<Gym>> _gymsNear(double lat, double lon) async {
    final c = store.gyms();
    final stale = c.at == null ||
        DateTime.now().difference(c.at!) > const Duration(days: 7) ||
        distanceM(lat, lon, c.lat, c.lon) > 800;
    if (stale && !_querying) {
      _querying = true;
      try {
        final res = await http
            .post(Uri.parse('https://overpass-api.de/api/interpreter'),
                headers: {'User-Agent': 'LiveFitness/1.0'}, body: {'data': overpassQuery(lat, lon)})
            .timeout(const Duration(seconds: 25));
        if (res.statusCode == 200) {
          final found = parseOverpass(jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>);
          await store.saveGyms(found, lat, lon, _seenGyms);
          return store.gyms().gyms;
        }
      } catch (e) {
        debugPrint('overpass: $e');
      } finally {
        _querying = false;
      }
    }
    return c.gyms;
  }

  /// iPhone: steps from midnight straight from the motion chip, the same
  /// number the widget reads. The step stream only counts from the first
  /// reading of the day, so it misses the morning before the app woke up.
  static const _stepsChannel = MethodChannel('livefitness/steps');

  Future<int> _iosStepsToday() async {
    if (!Platform.isIOS) return 0;
    try {
      return await _stepsChannel.invokeMethod<int>('today') ?? 0;
    } catch (e) {
      debugPrint('steps today: $e');
      return 0;
    }
  }

  Future<void> _publish(DateTime now) async {
    final day = dayKey(now);
    final counted = _steps.day == day ? _steps.carried + (_steps.last - _steps.base) : 0;
    final stepsToday = math.max(counted, await _iosStepsToday());
    await store.reload();
    final r = await store.saveReading(DayReading(day,
        steps: stepsToday,
        gymMin: _gym.day == day ? _gym.minutes : 0,
        bikeMin: _bike.day == day ? _bike.minutes : 0));
    await store.saveTrackerState({
      'gym': _gym.toJson(),
      'bike': _bike.toJson(),
      'steps': _steps.toJson(),
      'seen': _seenGyms.toList(),
    });

    if (r.active && !r.notifiedDone) {
      r.notifiedDone = true;
      await store.saveReading(r);
      await Notify.instance.dayDone(store.dayNumberIfDone(now));
    } else if (!r.active && (r.steps - _lastReminderSteps).abs() >= 500) {
      _lastReminderSteps = r.steps;
      await Notify.instance.scheduleReminder(_fmt(stepsGoal - r.steps), now: now);
    }

    if (_gym.inside) {
      await GymLive.instance.show(gym: _gymName.isEmpty ? 'Palestra' : _gymName, minutes: _gym.visitMinutes, done: r.active);
    } else {
      await GymLive.instance.end();
    }

    onStatus?.call(_status(r));
  }

  String _status(DayReading r) {
    if (r.active) return 'Giornata fatta.';
    if (_gym.inside) return 'In palestra: ${_gym.visitMinutes} di $gymGoalMin min.';
    if (r.bikeMin > 0) return 'Bici: ${r.bikeMin} di $bikeGoalMin min. Passi: ${_fmt(r.steps)}.';
    return 'Passi: ${_fmt(r.steps)} di ${_fmt(stepsGoal)}.';
  }

  static String _fmt(int n) {
    final s = n.clamp(0, 1 << 31).toString();
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
      b.write(s[i]);
    }
    return b.toString();
  }
}
