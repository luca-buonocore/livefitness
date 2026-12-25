/// Turns raw sensor readings into the three numbers of the day: steps,
/// minutes in a gym, minutes on a bike. Pure Dart, no plugins, so it runs
/// in the background isolate too and is covered by test/activity_test.dart.
library;

import 'dart:math' as math;

import 'economy.dart';

/// Calendar key of a local day, e.g. 2026-12-19.
String dayKey(DateTime t) =>
    '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

/// Whole local days from [a] to [b] (both reduced to midnight).
int daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

// ---------------------------------------------------------------------------
// The reading of one day, as the trackers write it
// ---------------------------------------------------------------------------

class DayReading {
  DayReading(this.day, {this.steps = 0, this.gymMin = 0, this.bikeMin = 0, this.notifiedDone = false});

  final String day;
  int steps;
  int gymMin;
  int bikeMin;

  /// The "giornata fatta" notification already went out for this day.
  bool notifiedDone;

  bool get active => isActiveDay(steps: steps, gymMin: gymMin, bikeMin: bikeMin);

  /// Readings only grow during a day: keep the best of the two.
  void mergeFrom(DayReading o) {
    if (o.day != day) return;
    steps = math.max(steps, o.steps);
    gymMin = math.max(gymMin, o.gymMin);
    bikeMin = math.max(bikeMin, o.bikeMin);
    notifiedDone = notifiedDone || o.notifiedDone;
  }

  Map<String, dynamic> toJson() =>
      {'day': day, 'steps': steps, 'gym': gymMin, 'bike': bikeMin, 'nd': notifiedDone};

  factory DayReading.fromJson(Map<String, dynamic> j) => DayReading(j['day'] as String,
      steps: (j['steps'] as num?)?.toInt() ?? 0,
      gymMin: (j['gym'] as num?)?.toInt() ?? 0,
      bikeMin: (j['bike'] as num?)?.toInt() ?? 0,
      notifiedDone: j['nd'] as bool? ?? false);
}

// ---------------------------------------------------------------------------
// Steps from a cumulative counter (Android step sensor counts since boot)
// ---------------------------------------------------------------------------

/// Keeps a baseline per day so a counter that only grows (and restarts at
/// reboot) becomes "steps today".
class StepCounterBaseline {
  StepCounterBaseline({this.day = '', this.base = 0, this.last = 0, this.carried = 0});

  String day;
  int base;
  int last;

  /// Steps counted today before a reboot reset the counter.
  int carried;

  int update(DateTime now, int counter) {
    final k = dayKey(now);
    if (k != day) {
      day = k;
      base = counter;
      carried = 0;
    } else if (counter < last) {
      // reboot: the counter started again from zero
      carried += last - base;
      base = 0;
    }
    last = counter;
    return carried + (counter - base);
  }

  Map<String, dynamic> toJson() => {'day': day, 'base': base, 'last': last, 'carried': carried};
  factory StepCounterBaseline.fromJson(Map<String, dynamic> j) => StepCounterBaseline(
      day: j['day'] as String? ?? '',
      base: (j['base'] as num?)?.toInt() ?? 0,
      last: (j['last'] as num?)?.toInt() ?? 0,
      carried: (j['carried'] as num?)?.toInt() ?? 0);
}

// ---------------------------------------------------------------------------
// Gyms
// ---------------------------------------------------------------------------

class Gym {
  const Gym(this.id, this.name, this.lat, this.lon, {this.radius = 60});
  final String id;
  final String name;
  final double lat, lon;

  /// Metres from the centre that still count as "inside".
  final double radius;

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'lat': lat, 'lon': lon, 'r': radius};
  factory Gym.fromJson(Map<String, dynamic> j) => Gym(j['id'] as String, j['name'] as String? ?? '',
      (j['lat'] as num).toDouble(), (j['lon'] as num).toDouble(),
      radius: (j['r'] as num?)?.toDouble() ?? 60);
}

/// Distance in metres between two points (haversine).
double distanceM(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371000.0;
  final p1 = lat1 * math.pi / 180, p2 = lat2 * math.pi / 180;
  final dp = (lat2 - lat1) * math.pi / 180, dl = (lon2 - lon1) * math.pi / 180;
  final a = math.sin(dp / 2) * math.sin(dp / 2) + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
  return 2 * r * math.asin(math.sqrt(a));
}

Gym? gymAt(double lat, double lon, double accuracyM, Iterable<Gym> gyms) {
  Gym? best;
  var bestD = double.infinity;
  for (final g in gyms) {
    final d = distanceM(lat, lon, g.lat, g.lon);
    // a poor fix may still be inside: allow part of its error
    if (d <= g.radius + math.min(accuracyM, 50) * .5 && d < bestD) {
      best = g;
      bestD = d;
    }
  }
  return best;
}

enum GymEvent { none, entered, left }

/// Measures one visit at a time. The day's gym minutes are the longest
/// visit, because 40 minutes means 40 minutes in the same gym.
///
/// The phone sends a position only when it moves (on iPhone, 15 m), and in
/// a gym you hardly move: silence after a fix inside means "still inside".
/// So every moment since the last fix inside counts, up to the first fix
/// outside, which is when you started walking away.
class GymTracker {
  GymTracker({this.day = ''});

  /// Silence longer than this is not counted (phone off, app killed).
  static const maxStill = Duration(hours: 3);

  /// Outside for this long ends the visit (GPS drifts indoors).
  static const leaveAfter = Duration(minutes: 5);

  String day;
  String? gymId;
  String gymName = '';
  DateTime? lastInside;
  DateTime? lastFix;

  /// Counted up to here; the first fix outside of a run of them.
  DateTime? anchor, outSince;
  int visitSec = 0;
  int bestSec = 0;

  int get minutes => bestSec ~/ 60;
  int get visitMinutes => visitSec ~/ 60;
  bool get inside => gymId != null;

  void _newDay(DateTime t) {
    final k = dayKey(t);
    if (k == day) return;
    day = k;
    bestSec = 0;
    visitSec = 0;
    if (gymId != null) anchor = t; // a visit across midnight starts again from 0
  }

  void _credit(DateTime t) {
    final a = anchor;
    if (a != null) {
      final gap = t.difference(a);
      if (gap > Duration.zero) visitSec += gap > maxStill ? 0 : gap.inSeconds;
    }
    anchor = t;
    bestSec = math.max(bestSec, visitSec);
  }

  GymEvent onFix(DateTime t, Gym? here) {
    _newDay(t);
    var ev = GymEvent.none;
    if (here != null) {
      if (gymId != here.id) {
        gymId = here.id;
        gymName = here.name;
        visitSec = 0;
        anchor = t;
        ev = GymEvent.entered;
      } else {
        // back inside after a drift outside: that time was inside too
        _credit(t);
      }
      lastInside = t;
      outSince = null;
    } else if (gymId != null) {
      if (outSince == null) {
        _credit(t); // still until now, walking away from here
        outSince = t;
      } else if (t.difference(outSince!) >= leaveAfter) {
        gymId = null;
        visitSec = 0;
        anchor = null;
        outSince = null;
        ev = GymEvent.left;
      }
    }
    lastFix = t;
    return ev;
  }

  /// No new position: the phone has not moved, so still inside.
  void onStill(DateTime t) {
    _newDay(t);
    if (gymId != null && outSince == null) _credit(t);
  }

  Map<String, dynamic> toJson() => {
        'day': day,
        'gym': gymId,
        'name': gymName,
        'in': lastInside?.toIso8601String(),
        'anchor': anchor?.toIso8601String(),
        'out': outSince?.toIso8601String(),
        'visit': visitSec,
        'best': bestSec,
      };

  factory GymTracker.fromJson(Map<String, dynamic> j) {
    final g = GymTracker(day: j['day'] as String? ?? '');
    g.gymId = j['gym'] as String?;
    g.gymName = j['name'] as String? ?? '';
    final s = j['in'] as String?;
    g.lastInside = s == null ? null : DateTime.tryParse(s);
    final an = j['anchor'] as String?;
    g.anchor = an == null ? g.lastInside : DateTime.tryParse(an);
    final out = j['out'] as String?;
    g.outSince = out == null ? null : DateTime.tryParse(out);
    g.visitSec = (j['visit'] as num?)?.toInt() ?? 0;
    g.bestSec = (j['best'] as num?)?.toInt() ?? 0;
    return g;
  }
}

// ---------------------------------------------------------------------------
// Bike
// ---------------------------------------------------------------------------

/// What the phone thinks the user is doing.
enum Motion { unknown, still, walking, running, cycling, vehicle }

/// Sums the minutes above 12 km/h on a bike, across all rides of the day.
///
/// Speed alone cannot tell a bike from a car in town, so a ride counts
/// only once the phone has said "cycling" at least once during it. Until
/// then its minutes wait aside; a "vehicle" reading, or a speed no bike
/// keeps up, throws the whole ride away.
class BikeTracker {
  BikeTracker({this.day = ''});

  static const minSpeed = bikeMinSpeedKmh / 3.6; // m/s
  static const maxSpeed = 45 / 3.6; // faster than this is a car or a train
  static const carSpeed = 38 / 3.6; // a bike in town does not go this fast
  static const maxGap = Duration(minutes: 2);

  String day;
  int sec = 0;
  DateTime? lastFast;

  /// The ride going on: seconds not yet counted, and what the phone said.
  int pending = 0;
  bool confirmed = false, rejected = false;
  DateTime? lastSeen;

  int get minutes => sec ~/ 60;

  void _endRide() {
    pending = 0;
    confirmed = false;
    rejected = false;
    lastFast = null;
  }

  /// [speed] in m/s from the GPS fix. [motion] from activity recognition.
  void onFix(DateTime t, double speed, Motion motion) {
    final k = dayKey(t);
    if (k != day) {
      day = k;
      sec = 0;
      _endRide();
    }
    // a long stop ends the ride
    if (lastSeen != null && t.difference(lastSeen!) > maxGap * 2) _endRide();
    lastSeen = t;

    if (motion == Motion.vehicle || speed > carSpeed) {
      rejected = true;
      pending = 0;
    }
    if (motion == Motion.cycling) confirmed = true;

    final fast = (motion == Motion.cycling || motion == Motion.unknown) && speed >= minSpeed && speed <= maxSpeed;
    if (fast && !rejected) {
      if (lastFast != null) {
        final gap = t.difference(lastFast!);
        if (gap > Duration.zero && gap <= maxGap) pending += gap.inSeconds;
      }
      lastFast = t;
    } else if (!fast) {
      lastFast = null;
    }
    if (confirmed && !rejected && pending > 0) {
      sec += pending;
      pending = 0;
    }
  }

  Map<String, dynamic> toJson() => {
        'day': day,
        'sec': sec,
        'fast': lastFast?.toIso8601String(),
        'seen': lastSeen?.toIso8601String(),
        'pending': pending,
        'ok': confirmed,
        'no': rejected,
      };
  factory BikeTracker.fromJson(Map<String, dynamic> j) {
    final b = BikeTracker(day: j['day'] as String? ?? '');
    b.sec = (j['sec'] as num?)?.toInt() ?? 0;
    final s = j['fast'] as String?;
    b.lastFast = s == null ? null : DateTime.tryParse(s);
    final seen = j['seen'] as String?;
    b.lastSeen = seen == null ? null : DateTime.tryParse(seen);
    b.pending = (j['pending'] as num?)?.toInt() ?? 0;
    b.confirmed = j['ok'] == true;
    b.rejected = j['no'] == true;
    return b;
  }
}

// ---------------------------------------------------------------------------
// Gyms from OpenStreetMap
// ---------------------------------------------------------------------------

/// Overpass QL for gyms within [radiusM] metres.
String overpassQuery(double lat, double lon, {int radiusM = 1500}) => '[out:json][timeout:20];('
    'nwr["leisure"="fitness_centre"](around:$radiusM,$lat,$lon);'
    'nwr["leisure"="sports_centre"]["sport"~"fitness|crossfit|weightlifting"](around:$radiusM,$lat,$lon);'
    'nwr["amenity"="gym"](around:$radiusM,$lat,$lon);'
    ');out center tags;';

/// Parses an Overpass JSON answer into gyms. Ways and relations come with
/// a centre; their size is not known, so they get a larger radius.
List<Gym> parseOverpass(Map<String, dynamic> json) {
  final out = <Gym>[];
  for (final e in (json['elements'] as List? ?? const [])) {
    final m = e as Map<String, dynamic>;
    final type = m['type'] as String? ?? 'node';
    final c = type == 'node' ? m : (m['center'] as Map<String, dynamic>?);
    if (c == null || c['lat'] == null || c['lon'] == null) continue;
    final tags = (m['tags'] as Map?)?.cast<String, dynamic>() ?? const {};
    out.add(Gym('$type/${m['id']}', (tags['name'] as String?) ?? 'Palestra', (c['lat'] as num).toDouble(),
        (c['lon'] as num).toDouble(),
        radius: type == 'node' ? 60 : 90));
  }
  return out;
}
