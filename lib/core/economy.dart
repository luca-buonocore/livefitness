/// LiveFitness economy and day rules. Pure functions, no Flutter imports,
/// so everything here is covered by unit tests in test/economy_test.dart.
library;

// ---------------------------------------------------------------------------
// Active day
// ---------------------------------------------------------------------------

const int stepsGoal = 7000; // 7.000 steps
const int gymGoalMin = 40; // 40 minutes in any gym
const int bikeGoalMin = 20; // 20 minutes on a bike above 12 km/h
const double bikeMinSpeedKmh = 12;

/// One of the three is enough, and they are all worth the same.
bool isActiveDay({required int steps, required int gymMin, required int bikeMin}) =>
    steps >= stepsGoal || gymMin >= gymGoalMin || bikeMin >= bikeGoalMin;

/// Progress towards the day, 0..1, the best of the three.
double dayProgress({required int steps, required int gymMin, required int bikeMin}) {
  final p = [steps / stepsGoal, gymMin / gymGoalMin, bikeMin / bikeGoalMin]
      .reduce((a, b) => a > b ? a : b);
  return p.clamp(0.0, 1.0);
}

// ---------------------------------------------------------------------------
// Multiplier (days in a row)
// ---------------------------------------------------------------------------

/// Start of each step of the ladder: x1, x1,5, x2, x3.
const List<int> ladderStarts = [0, 3, 7, 30];
const List<double> ladderMults = [1, 1.5, 2, 3];

/// Step of the ladder, 0..3.
int ladderLevel(int streak) =>
    streak >= 30 ? 3 : streak >= 7 ? 2 : streak >= 3 ? 1 : 0;

double multiplier(int streak) => ladderMults[ladderLevel(streak)];

/// A missed day drops one step, to the start of the previous step
/// (0, 0, 3, 7). Never to zero from the top.
int streakAfterMiss(int streak) => const [0, 0, 3, 7][ladderLevel(streak)];

/// Days in a row needed to reach the next step, or null at the top.
int? daysToNextLevel(int streak) {
  final l = ladderLevel(streak);
  return l >= 3 ? null : ladderStarts[l + 1] - streak;
}

/// "1,5" style, Italian decimal comma.
String formatMult(double m) =>
    m == m.roundToDouble() ? m.toInt().toString() : m.toString().replaceAll('.', ',');

// ---------------------------------------------------------------------------
// Plates (coins)
// ---------------------------------------------------------------------------

const int basePlates = 10;

/// Plates for one active day, with the streak already counting today.
int dailyPlates(int streak) => (basePlates * multiplier(streak)).round();

/// Milestone bonus: +50 every 10 days, +300 at multiples of 100,
/// +1000 at day 1000.
int milestoneBonus(int day) {
  if (day <= 0) return 0;
  if (day == 1000) return 1000;
  if (day % 100 == 0) return 300;
  if (day % 10 == 0) return 50;
  return 0;
}

bool isMilestone(int day) => milestoneBonus(day) > 0;

// ---------------------------------------------------------------------------
// Freezes
// ---------------------------------------------------------------------------

const int maxFreezes = 2;

/// One freeze every 7 training days (total, not in a row), at most 2.
int freezesAfterActiveDay({required int totalDays, required int freezes}) =>
    totalDays > 0 && totalDays % 7 == 0 && freezes < maxFreezes ? freezes + 1 : freezes;

// ---------------------------------------------------------------------------
// Chests
// ---------------------------------------------------------------------------

/// Days that end in 5: 5, 15, 25...
bool hasChest(int day) => day > 0 && day % 10 == 5;

class ChestResult {
  const ChestResult.plates(this.plates) : decoration = null;
  const ChestResult.decoration(this.decoration) : plates = 0;
  final int plates;
  final String? decoration;
  bool get isDecoration => decoration != null;

  @override
  bool operator ==(Object other) =>
      other is ChestResult && other.plates == plates && other.decoration == decoration;
  @override
  int get hashCode => Object.hash(plates, decoration);
  @override
  String toString() => isDecoration ? 'ChestResult($decoration)' : 'ChestResult($plates)';
}

/// 32-bit multiply that stays exact on the web, where ints are doubles.
int _imul(int a, int b) {
  final ah = (a >> 16) & 0xFFFF, al = a & 0xFFFF;
  final bh = (b >> 16) & 0xFFFF, bl = b & 0xFFFF;
  return ((al * bl) + ((((ah * bl) + (al * bh)) & 0xFFFF) << 16)) & 0xFFFFFFFF;
}

/// mulberry32, the same generator as the prototype.
double Function() seededRandom(int seed) {
  var a = seed & 0xFFFFFFFF;
  return () {
    a = (a + 0x6D2B79F5) & 0xFFFFFFFF;
    var t = a;
    t = _imul(t ^ (t >>> 15), t | 1);
    t = (t ^ ((t + _imul(t ^ (t >>> 7), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    return ((t ^ (t >>> 14)) & 0xFFFFFFFF) / 4294967296;
  };
}

const double chestDecorationChance = 0.25;
const int chestMinPlates = 10;
const int chestMaxPlates = 40;

/// What is inside the chest of [day]. Fixed seed tied to the day: the same
/// day always gives the same content.
ChestResult chestRoll(int day) {
  final r = seededRandom(day * 7919 + 13);
  final a = r(), b = r();
  if (a < chestDecorationChance) {
    return ChestResult.decoration(decorations[(b * decorations.length).floor()].key);
  }
  return ChestResult.plates(chestMinPlates + (b * (chestMaxPlates - chestMinPlates + 1)).floor());
}

// ---------------------------------------------------------------------------
// Shop catalogue
// ---------------------------------------------------------------------------

class ShopItem {
  const ShopItem(this.key, this.name, this.price, {this.foot = 1, this.fromDay = 0});
  final String key;
  final String name;
  final int price;
  final int foot; // footprint, foot x foot lots
  final int fromDay; // wonders unlock on this day
}

const List<ShopItem> decorations = [
  ShopItem('cespuglio', 'Cespuglio', 3),
  ShopItem('albero', 'Albero', 4),
  ShopItem('aiuola', 'Aiuola', 5),
  ShopItem('bandiera', 'Bandiera', 5),
  ShopItem('panchina', 'Panchina', 6),
  ShopItem('lampione', 'Lampione', 8),
  ShopItem('manubrio', 'Manubrio', 8),
  ShopItem('vasi', 'Vasi di fiori', 5),
  ShopItem('palma', 'Palma', 6),
  ShopItem('bici', 'Bici', 7),
  ShopItem('kettlebell', 'Kettlebell gigante', 9),
];

const List<ShopItem> houses = [
  ShopItem('casa', 'Casa semplice', 10),
  ShopItem('casab', 'Casa B', 10),
  ShopItem('cubo', 'Casa a cubo', 25),
];

const List<ShopItem> wonders = [
  ShopItem('torre', 'Torre di piastre', 60, foot: 1, fromDay: 10),
  ShopItem('palestra', 'Palestra', 120, foot: 2, fromDay: 20),
  ShopItem('bruno', 'Statua di Bruno', 80, foot: 1, fromDay: 30),
  ShopItem('fontana', 'Fontana del kettlebell', 120, foot: 2, fromDay: 40),
  ShopItem('arco', 'Arco del bilanciere', 120, foot: 2, fromDay: 50),
  ShopItem('faro', 'Faro di piastre', 90, foot: 1, fromDay: 60),
  ShopItem('mulino', 'Mulino a manubri', 150, foot: 2, fromDay: 70),
  ShopItem('ruota', 'Ruota panoramica', 180, foot: 2, fromDay: 80),
  ShopItem('arena', 'Arena', 200, foot: 2, fromDay: 90),
  ShopItem('castello', 'Castello', 500, foot: 3, fromDay: 100),
  ShopItem('velodromo', 'Velodromo', 250, foot: 2, fromDay: 150),
  ShopItem('piramide', 'Piramide di piastre', 300, foot: 2, fromDay: 200),
  ShopItem('tempio', 'Tempio della costanza', 350, foot: 2, fromDay: 300),
  ShopItem('grattacielo', 'Grattacielo', 360, foot: 1, fromDay: 360),
  ShopItem('giardino', 'Giardino di siepi', 450, foot: 2, fromDay: 500),
  ShopItem('colosso', 'Colosso di Bruno', 3000, foot: 5, fromDay: 1000),
];

final Map<String, ShopItem> catalog = {
  for (final i in [...decorations, ...houses, ...wonders]) i.key: i,
};

ShopItem? wonderUnlockedOn(int day) {
  for (final w in wonders) {
    if (w.fromDay == day) return w;
  }
  return null;
}

/// Next wonder still to unlock after [day], or null.
ShopItem? nextWonder(int day) {
  for (final w in wonders) {
    if (w.fromDay > day) return w;
  }
  return null;
}

bool canBuy({required ShopItem item, required int plates, required int day, bool owned = false}) =>
    !owned && day >= item.fromDay && plates >= item.price;

/// Wonders for the shop: the ones you already own go to the bottom.
List<ShopItem> wondersForShop(bool Function(String key) owned) {
  final list = [...wonders];
  // stable sort
  final indexed = list.asMap().entries.toList()
    ..sort((a, b) {
      final oa = owned(a.value.key) ? 1 : 0, ob = owned(b.value.key) ? 1 : 0;
      return oa != ob ? oa - ob : a.key - b.key;
    });
  return [for (final e in indexed) e.value];
}

class IslandStyle {
  const IslandStyle(this.id, this.name, this.price, this.land, this.road, this.edge, this.sky);
  final String id;
  final String name;
  final int price;
  final List<int> land; // two alternating colours
  final List<int> road;
  final List<int> edge; // left and right faces
  final List<int> sky; // top, middle gradient
}

const List<IslandStyle> islandStyles = [
  IslandStyle('smeraldo', 'Smeraldo', 0, [0xFF22BC6C, 0xFF1EB466], [0xFFE4E4E4, 0xFFEDEDED],
      [0xFF118048, 0xFF0C6B3D], [0xFFE6F5EC, 0xFFF3F3F3]),
  IslandStyle('sabbia', 'Sabbia', 120, [0xFFF2DDA6, 0xFFEED596], [0xFFFFFFFF, 0xFFF7F3EA],
      [0xFFC9A866, 0xFFB39254], [0xFFDDF0F6, 0xFFEAF6F9]),
  IslandStyle('notte', 'Notte', 150, [0xFF1F6B45, 0xFF1A5E3C], [0xFF3A3A3A, 0xFF333333],
      [0xFF0E3B24, 0xFF0A2D1B], [0xFFDCE3E0, 0xFFC9D3CE]),
  IslandStyle('neve', 'Neve', 150, [0xFFF4F9FB, 0xFFEAF3F7], [0xFFD6E2E8, 0xFFCCDAE2],
      [0xFFB8CCD6, 0xFFA3BBC7], [0xFFEEF4F7, 0xFFF6F9FA]),
];

IslandStyle styleById(String id) =>
    islandStyles.firstWhere((s) => s.id == id, orElse: () => islandStyles.first);

// ---------------------------------------------------------------------------
// Island geometry
// ---------------------------------------------------------------------------

const int gridG = 20;
const double tileW = 28;
const double tileH = 14;
const double gridTop = 330;
const List<int> roadsU = [1, 5, 9, 13, 17];
const List<int> roadsV = [2, 6, 10, 14, 18];
const int piazzaU = 9, piazzaV = 10;

/// Side N of the island for a number of training days.
int islandSide(int days) {
  if (days < 10) return 6;
  if (days < 25) return 8;
  if (days < 45) return 10;
  if (days < 70) return 12;
  if (days < 100) return 14;
  if (days < 150) return 16;
  if (days < 250) return 18;
  return 20;
}

/// Offset of the centred island inside the 20x20 grid.
int islandOffset(int days) => (gridG - islandSide(days)) ~/ 2;

bool isRoad(int u, int v) =>
    roadsU.contains(u) || roadsV.contains(v) || (u == piazzaU && v == piazzaV);

double gridX(num u, num v) => gridG * tileW + (u - v) * tileW;
double gridY(num u, num v) => gridTop + (u + v) * tileH;

/// Screen (world) point to grid coordinates, inverse of the tile centre.
({double u, double v}) worldToGrid(double wx, double wy) {
  final p = (wx - gridG * tileW) / tileW;
  final q = (wy - gridTop) / tileH - 1;
  return (u: (p + q) / 2, v: (q - p) / 2);
}

class Lot {
  const Lot(this.u, this.v, this.foot);
  final int u, v, foot;
}

/// True when a piece of [foot] x [foot] fits at (u, v): inside the island,
/// off the roads and not on another piece.
bool fits({
  required int days,
  required Iterable<Lot> taken,
  required int u,
  required int v,
  required int foot,
}) {
  final n = islandSide(days), o = (gridG - n) ~/ 2;
  final occ = <int>{};
  for (final p in taken) {
    for (var a = 0; a < p.foot; a++) {
      for (var b = 0; b < p.foot; b++) {
        occ.add((p.u + a) * 100 + p.v + b);
      }
    }
  }
  for (var a = 0; a < foot; a++) {
    for (var b = 0; b < foot; b++) {
      final x = u + a, y = v + b;
      if (x < o || x >= o + n || y < o || y >= o + n) return false;
      if (isRoad(x, y) || occ.contains(x * 100 + y)) return false;
    }
  }
  return true;
}

// ---------------------------------------------------------------------------
// Day transitions
// ---------------------------------------------------------------------------

/// Days without activity after which the island hides until you train again.
const int hideIslandAfterIdle = 4;

class DayCounters {
  const DayCounters({
    required this.totalDays,
    required this.streak,
    required this.freezes,
    required this.idle,
    required this.plates,
  });
  final int totalDays; // never goes back
  final int streak; // days in a row, for the multiplier only
  final int freezes;
  final int idle; // days without activity, not covered by a freeze
  final int plates;

  DayCounters copyWith({int? totalDays, int? streak, int? freezes, int? idle, int? plates}) =>
      DayCounters(
        totalDays: totalDays ?? this.totalDays,
        streak: streak ?? this.streak,
        freezes: freezes ?? this.freezes,
        idle: idle ?? this.idle,
        plates: plates ?? this.plates,
      );
}

class ActiveDayResult {
  const ActiveDayResult(this.after, this.earned, this.freezeEarned);
  final DayCounters after;
  final int earned; // plates for the day (bonus and chest come in the flow)
  final bool freezeEarned;
}

/// The day became active: the number goes up, the streak too.
ActiveDayResult applyActiveDay(DayCounters c) {
  final total = c.totalDays + 1, streak = c.streak + 1;
  final earned = dailyPlates(streak);
  final fr = freezesAfterActiveDay(totalDays: total, freezes: c.freezes);
  return ActiveDayResult(
    c.copyWith(totalDays: total, streak: streak, freezes: fr, idle: 0, plates: c.plates + earned),
    earned,
    fr > c.freezes,
  );
}

enum MissOutcome { frozen, dropped }

class MissedDayResult {
  const MissedDayResult(this.after, this.outcome);
  final DayCounters after;
  final MissOutcome outcome;
}

/// A day closed without activity. A freeze keeps streak, step and island;
/// otherwise the streak drops one step and the idle counter grows.
/// The total never changes.
MissedDayResult applyMissedDay(DayCounters c) {
  if (c.freezes > 0) {
    return MissedDayResult(c.copyWith(freezes: c.freezes - 1), MissOutcome.frozen);
  }
  return MissedDayResult(
    c.copyWith(streak: streakAfterMiss(c.streak), idle: c.idle + 1),
    MissOutcome.dropped,
  );
}

bool islandHidden(int idle) => idle >= hideIslandAfterIdle;
