import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/activity.dart';

/// What the background tracker and the app share on the phone. Both sides
/// call [SharedPreferences.reload] before reading, because they may run
/// in two isolates.
class SensorStore {
  SensorStore(this.prefs);
  final SharedPreferences prefs;

  static const _kReadings = 'lf.readings.v1';
  static const _kTracker = 'lf.tracker.v1';
  static const _kGyms = 'lf.gyms.v1';
  static const appStateKey = 'livefitness.state.v1';

  static Future<SensorStore> open() async => SensorStore(await SharedPreferences.getInstance());

  Future<void> reload() => prefs.reload();

  Map<String, DayReading> readings() {
    final raw = prefs.getString(_kReadings);
    if (raw == null) return {};
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return m.map((k, v) => MapEntry(k, DayReading.fromJson(Map<String, dynamic>.from(v as Map))));
    } catch (_) {
      return {};
    }
  }

  DayReading? reading(String day) => readings()[day];

  /// Saves [r], merged with what is already there; keeps 21 days.
  Future<DayReading> saveReading(DayReading r) async {
    final all = readings();
    final cur = all[r.day];
    if (cur != null) r.mergeFrom(cur);
    all[r.day] = r;
    final keys = all.keys.toList()..sort();
    while (keys.length > 21) {
      all.remove(keys.removeAt(0));
    }
    await prefs.setString(_kReadings, jsonEncode(all.map((k, v) => MapEntry(k, v.toJson()))));
    return r;
  }

  Map<String, dynamic> trackerState() {
    final raw = prefs.getString(_kTracker);
    if (raw == null) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  Future<void> saveTrackerState(Map<String, dynamic> j) => prefs.setString(_kTracker, jsonEncode(j));

  /// Gyms found on OpenStreetMap, with the place and time of the query.
  ({List<Gym> gyms, double lat, double lon, DateTime? at}) gyms() {
    final raw = prefs.getString(_kGyms);
    if (raw == null) return (gyms: const [], lat: 0, lon: 0, at: null);
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      return (
        gyms: [for (final g in j['gyms'] as List) Gym.fromJson(Map<String, dynamic>.from(g as Map))],
        lat: (j['lat'] as num).toDouble(),
        lon: (j['lon'] as num).toDouble(),
        at: DateTime.tryParse(j['at'] as String? ?? ''),
      );
    } catch (_) {
      return (gyms: const [], lat: 0, lon: 0, at: null);
    }
  }

  /// Keeps the gyms already seen, so a gym stays known after the first visit.
  Future<void> saveGyms(List<Gym> found, double lat, double lon, Set<String> seen) async {
    final old = gyms().gyms.where((g) => seen.contains(g.id));
    final byId = {for (final g in [...old, ...found]) g.id: g};
    await prefs.setString(
        _kGyms,
        jsonEncode({
          'gyms': byId.values.map((g) => g.toJson()).toList(),
          'lat': lat,
          'lon': lon,
          'at': DateTime.now().toIso8601String(),
        }));
  }

  /// The training day number today will have once it counts, read from
  /// the app state (for the notification text).
  int dayNumberIfDone(DateTime now) {
    final raw = prefs.getString(appStateKey);
    if (raw == null) return 1;
    try {
      final j = jsonDecode(raw) as Map;
      final total = (j['totalDays'] as num?)?.toInt() ?? 0;
      final base = DateTime.tryParse(j['baseDate'] as String? ?? '');
      final idx = (j['dayIndex'] as num?)?.toInt() ?? 0;
      final countedToday = j['todayCounted'] == true &&
          base != null &&
          dayKey(base.add(Duration(days: idx))) == dayKey(now);
      return countedToday ? total : total + 1;
    } catch (_) {
      return 1;
    }
  }
}
