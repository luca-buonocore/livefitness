import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../art/bruno.dart';
import '../core/economy.dart';
import 'friends.dart';

class Placed {
  Placed(this.id, this.k, this.u, this.v, this.f);
  final String id;
  final String k;
  int u, v;
  final int f;
  Lot get lot => Lot(u, v, f);
  Map<String, dynamic> toJson() => {'id': id, 'k': k, 'u': u, 'v': v, 'f': f};
  factory Placed.fromJson(Map<String, dynamic> j) =>
      Placed(j['id'] as String, j['k'] as String, j['u'] as int, j['v'] as int, j['f'] as int);
}

/// Reward screens, one at a time, only "Continua".
enum RewardStep { day, coins, chest, mile, name }

enum Mood { festa, carica, attesa, promemoria, ieri, dramma, nascosta, congelato }

class BrunoState {
  const BrunoState(this.mood, this.pose, this.fade, this.line);
  final Mood mood;
  final BrunoPose pose;
  final double fade;
  final String line;
}

String fmtInt(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
String giorni(int n) => n == 1 ? '1 giorno' : '$n giorni';

/// The single model of the app. Every screen reads it and calls its
/// methods; it saves itself on the phone after each change.
class AppModel extends ChangeNotifier {
  AppModel._(this._prefs);

  static const _key = 'livefitness.state.v1';
  final SharedPreferences? _prefs;

  // --- onboarding
  bool onboarded = false;
  bool locationAlways = false;
  bool motionAllowed = false;

  // --- simulated clock
  DateTime baseDate = DateTime(2026, 12, 1);
  int dayIndex = 0;
  int hour = 9;

  // --- fake sensors, today
  int steps = 0;
  int gymMin = 0;
  int bikeMin = 0;
  bool todayCounted = false;
  bool frozeYesterday = false;

  // --- counters
  int totalDays = 0;
  int streak = 0;
  int freezes = 0;
  int idle = 0;
  int plates = 0;
  List<String> history = []; // closed days: on, ice, off

  // --- island
  List<Placed> placed = [];
  List<String> inventory = [];
  int uid = 100;
  String style = 'smeraldo';
  List<String> ownStyles = ['smeraldo'];
  String islandName = '';

  // --- reward flow
  List<RewardStep> reward = [];
  int rewardIndex = 0;
  int rewardDay = 0;
  int rewardEarned = 0;
  int rewardStreak = 0;
  bool chestDone = true;
  ChestResult? chestGot;
  bool bonusDone = true;
  bool openShopOnIsland = false;

  // --- friends
  Map<String, int> nudgedOn = {};

  // --- debug
  bool debugReduceMotion = false;
  String log = '';

  /// Transient "push notification" shown at the top, not saved.
  String? banner;
  Timer? _bannerTimer;

  static Future<AppModel> load() async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {
      prefs = null;
    }
    final m = AppModel._(prefs);
    final raw = prefs?.getString(_key);
    if (raw != null) {
      try {
        m.restore(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        // corrupted state: start fresh
      }
    } else {
      m.hour = DateTime.now().hour;
      final now = DateTime.now();
      m.baseDate = DateTime(now.year, now.month, now.day);
    }
    return m;
  }

  /// For tests: a model that does not touch the disk.
  factory AppModel.memory() => AppModel._(null);

  // -------------------------------------------------------------------------
  // Derived
  // -------------------------------------------------------------------------

  DateTime get today => baseDate.add(Duration(days: dayIndex));
  bool get activeNow => isActiveDay(steps: steps, gymMin: gymMin, bikeMin: bikeMin);
  double get progress => todayCounted ? 1 : dayProgress(steps: steps, gymMin: gymMin, bikeMin: bikeMin);
  bool get hidden => islandHidden(idle);
  int get side => islandSide(totalDays);
  bool get inReward => reward.isNotEmpty;
  RewardStep? get rewardStep => inReward ? reward[rewardIndex] : null;
  bool get motionOff => debugReduceMotion;

  bool owns(String k) => placed.any((p) => p.k == k) || inventory.contains(k);

  int get stepsMissing => (stepsGoal - steps).clamp(1, stepsGoal);

  BrunoState get bruno {
    final n = totalDays;
    if (todayCounted) {
      final w = wonderUnlockedOn(n);
      final line = w != null
          ? 'GIORNO $n! In negozio c’è ${_art(w.name)}, corri a vederla!'
          : '$n GIORNI DI ALLENAMENTO! Sono fierissimo di te!';
      return BrunoState(Mood.festa, BrunoPose.esulta, 0, line);
    }
    if (hidden) {
      return const BrunoState(
          Mood.nascosta, BrunoPose.esausto, .9, 'Non vedo più l’isola. Sono sfinito. Torna, ti prego!');
    }
    if (idle >= 2) {
      return BrunoState(Mood.dramma, BrunoPose.esausto, .9,
          '${giorni(idle)} senza allenamento. Sono sfinito. Torna, ti prego!');
    }
    if (idle == 1) {
      return const BrunoState(Mood.ieri, BrunoPose.deluso, .6,
          'Ieri niente allenamento. Ci sono rimasto male. Oggi si recupera, vero?');
    }
    if (frozeYesterday && hour < 20) {
      return const BrunoState(
          Mood.congelato, BrunoPose.felice, .3, 'Congelamento usato! L’isola è salva. Oggi però si cammina!');
    }
    final miss = fmtInt(stepsMissing);
    if (hour >= 20) {
      return BrunoState(Mood.promemoria, BrunoPose.deluso, .6,
          'Mancano $miss passi e l’isola aspetta il pezzo di oggi! Non lasciarmi solo!');
    }
    if (hour >= 12 || steps > 0 || gymMin > 0 || bikeMin > 0) {
      return BrunoState(Mood.attesa, BrunoPose.felice, .3, 'Ancora $miss passi e la giornata è nostra!');
    }
    return BrunoState(Mood.carica, BrunoPose.felice, 0, 'Nuovo giorno! Il ${n + 1} ci aspetta, andiamo a prenderlo!');
  }

  static String _art(String name) {
    if (RegExp(r'^[AEIOU]').hasMatch(name)) return 'l’$name';
    if (name.startsWith('Faro') || name.startsWith('Mulino') || name.startsWith('Colosso') || name.startsWith('Castello')) {
      return 'il $name';
    }
    return 'la $name';
  }

  DayCounters get _counters =>
      DayCounters(totalDays: totalDays, streak: streak, freezes: freezes, idle: idle, plates: plates);
  void _setCounters(DayCounters c) {
    totalDays = c.totalDays;
    streak = c.streak;
    freezes = c.freezes;
    idle = c.idle;
    plates = c.plates;
  }

  // -------------------------------------------------------------------------
  // Onboarding
  // -------------------------------------------------------------------------

  void grantLocation(bool always) {
    locationAlways = always;
    _changed();
  }

  void grantMotion() {
    motionAllowed = true;
    _changed();
  }

  void finishOnboarding() {
    onboarded = true;
    _changed();
  }

  // -------------------------------------------------------------------------
  // Fake sensors (debug panel)
  // -------------------------------------------------------------------------

  void addSteps(int n) => _sensor(() => steps += n, '+${fmtInt(n)} passi.');
  void gym40() => _sensor(() => gymMin = gymGoalMin, 'Palestra rilevata: 40 min dentro.');
  void bike20() => _sensor(() => bikeMin = bikeGoalMin, 'Bici rilevata: 20 min sopra 12 km/h.');

  void setHour(int h) {
    hour = h;
    if (h >= 20 && !todayCounted) {
      _notify('Mancano ${fmtInt(stepsMissing)} passi e l’isola aspetta il pezzo di oggi! Non lasciarmi solo!');
    }
    log = 'Ore ${h.toString().padLeft(2, '0')}:00.';
    _changed();
  }

  void _sensor(void Function() apply, String label) {
    apply();
    log = label;
    if (!todayCounted && activeNow) _commitDay();
    _changed();
  }

  void _commitDay() {
    final r = applyActiveDay(_counters);
    _setCounters(r.after);
    todayCounted = true;
    frozeYesterday = false;
    final d = totalDays;
    reward = [
      RewardStep.day,
      RewardStep.coins,
      if (hasChest(d)) RewardStep.chest,
      if (isMilestone(d)) RewardStep.mile,
      if (islandName.isEmpty && d >= 10 && d % 10 == 0) RewardStep.name,
    ];
    rewardIndex = 0;
    rewardDay = d;
    rewardEarned = r.earned;
    rewardStreak = streak;
    chestDone = !hasChest(d);
    chestGot = null;
    bonusDone = !isMilestone(d);
    log = 'Giornata attiva. Giorno $d: +${r.earned} piastre (10 × ${formatMult(multiplier(streak))}).'
        '${r.freezeEarned ? ' Un congelamento in più.' : ''}';
    _notify(bruno.line);
  }

  /// Midnight: the day closes.
  void nextDay() {
    _closeDay();
    _changed();
  }

  /// A whole day passes without activity.
  void skipDay() {
    if (todayCounted) _closeDay();
    _closeDay();
    _changed();
  }

  void _closeDay() {
    if (todayCounted) {
      history.add('on');
      frozeYesterday = false;
      log = 'Mezzanotte: giornata chiusa. $totalDays giorni di allenamento.';
    } else {
      final r = applyMissedDay(_counters);
      _setCounters(r.after);
      if (r.outcome == MissOutcome.frozen) {
        history.add('ice');
        frozeYesterday = true;
        log = 'Giornata ferma, coperta da un congelamento. Serie e gradino restano. Congelamenti: $freezes.';
        _notify('Congelamento usato! L’isola è salva. Oggi però si cammina!');
      } else {
        history.add('off');
        frozeYesterday = false;
        log = hidden
            ? 'Giornata ferma, ${giorni(idle)} fermo: isola nascosta. Il conteggio resta $totalDays.'
            : 'Giornata ferma: serie a $streak (×${formatMult(multiplier(streak))}). Il conteggio resta $totalDays.';
        _notify(bruno.line);
      }
    }
    if (history.length > 60) history = history.sublist(history.length - 60);
    dayIndex += 1;
    hour = 9;
    steps = 0;
    gymMin = 0;
    bikeMin = 0;
    todayCounted = false;
  }

  void _notify(String text) {
    banner = text;
    _bannerTimer?.cancel();
    _bannerTimer = Timer(const Duration(seconds: 5), () {
      banner = null;
      notifyListeners();
    });
  }

  void dismissBanner() {
    banner = null;
    _bannerTimer?.cancel();
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Reward flow
  // -------------------------------------------------------------------------

  void openChest() {
    if (chestDone) return;
    final g = chestRoll(rewardDay);
    chestGot = g;
    chestDone = true;
    if (g.isDecoration) {
      inventory.add(g.decoration!);
      log = 'Forziere aperto: ${catalog[g.decoration]!.name} in magazzino.';
    } else {
      plates += g.plates;
      log = 'Forziere aperto: +${g.plates} piastre.';
    }
    _changed();
  }

  /// "Continua". Returns true when the flow ended.
  bool rewardNext({String? name}) {
    final step = rewardStep;
    if (step == null) return true;
    if (step == RewardStep.chest && !chestDone) {
      openChest();
      return false;
    }
    if (step == RewardStep.name) {
      final n = (name ?? '').trim();
      if (n.isEmpty) return false;
      islandName = n.length > 22 ? n.substring(0, 22) : n;
    }
    if (rewardIndex >= reward.length - 1) {
      _endReward();
      return true;
    }
    rewardIndex += 1;
    if (reward[rewardIndex] == RewardStep.mile && !bonusDone) {
      plates += milestoneBonus(rewardDay);
      bonusDone = true;
    }
    _changed();
    return false;
  }

  /// "Più tardi", only on the island name.
  void rewardLater() {
    if (rewardStep != RewardStep.name) return;
    _endReward();
  }

  void _endReward() {
    final w = wonderUnlockedOn(rewardDay);
    openShopOnIsland = reward.contains(RewardStep.mile) && w != null && !owns(w.key) && plates >= w.price;
    reward = [];
    rewardIndex = 0;
    _changed();
  }

  void consumeOpenShop() {
    openShopOnIsland = false;
    _changed();
  }

  // -------------------------------------------------------------------------
  // Island: build, move, stow, style, name
  // -------------------------------------------------------------------------

  Iterable<Lot> lotsExcept(String? id) => placed.where((p) => p.id != id).map((p) => p.lot);

  bool canPlace(int u, int v, int foot, {String? except}) =>
      fits(days: totalDays, taken: lotsExcept(except), u: u, v: v, foot: foot);

  /// Buys (or takes from the warehouse) and places a piece. Returns the id.
  String? place(String k, int u, int v, {int? fromInventory}) {
    final item = catalog[k]!;
    if (!canPlace(u, v, item.foot)) return null;
    if (fromInventory == null) {
      if (!canBuy(item: item, plates: plates, day: totalDays, owned: wonders.contains(item) && owns(k))) return null;
      plates -= item.price;
      log = '${item.name} sull’isola, ${item.price} piastre spese. Ne restano $plates.';
    } else {
      inventory.removeAt(fromInventory);
      log = '${item.name} tolto dal magazzino e messo sull’isola.';
    }
    final id = 'p${uid++}';
    placed.add(Placed(id, k, u, v, item.foot));
    _changed();
    return id;
  }

  /// Drag ends: if the piece fits it moves, otherwise it goes back.
  bool moveTo(String id, int u, int v) {
    final p = placed.firstWhere((x) => x.id == id);
    if (!canPlace(u, v, p.f, except: id)) {
      log = 'Lì non ci sta: è tornato al suo posto.';
      _changed();
      return false;
    }
    p.u = u;
    p.v = v;
    log = '${catalog[p.k]!.name} spostato.';
    _changed();
    return true;
  }

  void stow(String id) {
    final p = placed.firstWhere((x) => x.id == id);
    placed.remove(p);
    inventory.add(p.k);
    log = '${catalog[p.k]!.name} in magazzino. Lo rimetti dal Negozio, gratis.';
    _changed();
  }

  /// Buys a style or switches to one already owned.
  bool useStyle(String id) {
    final s = styleById(id);
    if (!ownStyles.contains(id)) {
      if (plates < s.price) return false;
      plates -= s.price;
      ownStyles.add(id);
      log = 'Stile ${s.name} comprato per ${s.price} piastre.';
    }
    style = id;
    _changed();
    return true;
  }

  void rename(String name) {
    final n = name.trim();
    if (n.isEmpty) return;
    islandName = n.length > 22 ? n.substring(0, 22) : n;
    _changed();
  }

  // -------------------------------------------------------------------------
  // Friends
  // -------------------------------------------------------------------------

  int nudgeDaysLeft(String friendId) {
    final sent = nudgedOn[friendId];
    if (sent == null) return 0;
    return (sent + 3 - dayIndex).clamp(0, 3);
  }

  void nudge(Friend f) {
    if (nudgeDaysLeft(f.id) > 0) return;
    nudgedOn[f.id] = dayIndex;
    log = 'Messaggio mandato a ${f.name}. Il prossimo tra 3 giorni.';
    _changed();
  }

  // -------------------------------------------------------------------------
  // Debug
  // -------------------------------------------------------------------------

  void setReduceMotion(bool v) {
    debugReduceMotion = v;
    _changed();
  }

  void reset() {
    final fresh = AppModel.memory();
    restore(fresh.toJson());
    final now = DateTime.now();
    baseDate = DateTime(now.year, now.month, now.day);
    hour = now.hour;
    _changed();
  }

  static List<Placed> _starter() => [
        ['casa', 8, 8], ['casab', 10, 8], ['albero', 7, 7], ['albero', 11, 11],
        ['cubo', 12, 8], ['panchina', 8, 11], ['aiuola', 11, 12], ['cespuglio', 7, 9],
      ].asMap().entries.map((e) => Placed('s${e.key}', e.value[0] as String, e.value[1] as int, e.value[2] as int, 1)).toList();

  /// Presets: Giorno 0 / 9 / 14 / 99.
  void preset(int d) {
    final (ob, loc, mot, rm) = (onboarded, locationAlways, motionAllowed, debugReduceMotion);
    reset();
    onboarded = ob;
    locationAlways = loc;
    motionAllowed = mot;
    debugReduceMotion = rm;
    dayIndex = d + 3;
    hour = 9;
    switch (d) {
      case 0:
        log = 'Giorno 0: isola 6×6 vuota.';
      case 9:
        _setCounters(const DayCounters(totalDays: 9, streak: 9, freezes: 1, idle: 0, plates: 26));
        placed = _starter();
        log = 'Giorno 9, serie di 9 (×2). Domani: bonus, torre in negozio e il nome dell’isola.';
      case 14:
        _setCounters(const DayCounters(totalDays: 14, streak: 14, freezes: 2, idle: 0, plates: 38));
        placed = [..._starter(), Placed('w0', 'torre', 11, 7, 1)];
        inventory = ['lampione'];
        islandName = 'Kettle Bay';
        log = 'Giorno 14, serie di 14 (×2). Domani arriva un forziere.';
      case 99:
        _setCounters(const DayCounters(totalDays: 99, streak: 41, freezes: 2, idle: 0, plates: 214));
        const w = [
          ['torre', 14, 7, 1], ['palestra', 3, 11, 2], ['bruno', 10, 11, 1], ['fontana', 14, 11, 2],
          ['arco', 3, 7, 2], ['faro', 15, 4, 1], ['mulino', 11, 3, 2], ['ruota', 15, 15, 2], ['arena', 3, 3, 2],
        ];
        placed = [
          ..._starter(),
          for (var n = 0; n < w.length; n++)
            Placed('w$n', w[n][0] as String, w[n][1] as int, w[n][2] as int, w[n][3] as int),
        ];
        islandName = 'Piastralandia';
        log = 'Giorno 99, serie di 41 (×3). Domani: +300 piastre e il castello in negozio.';
    }
    history = [
      'off', 'off', 'off',
      for (var i = 0; i < d - streak; i++) 'on',
      if (d > streak) 'off',
      for (var i = 0; i < streak; i++) 'on',
    ];
    dayIndex = history.length;
    _changed();
  }

  // -------------------------------------------------------------------------
  // Persistence
  // -------------------------------------------------------------------------

  Timer? _saveTimer;

  void _changed() {
    notifyListeners();
    if (_prefs == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 150), save);
  }

  Future<void> save() async => _prefs?.setString(_key, jsonEncode(toJson()));

  Map<String, dynamic> toJson() => {
        'onboarded': onboarded,
        'locationAlways': locationAlways,
        'motionAllowed': motionAllowed,
        'baseDate': baseDate.toIso8601String(),
        'dayIndex': dayIndex,
        'hour': hour,
        'steps': steps,
        'gymMin': gymMin,
        'bikeMin': bikeMin,
        'todayCounted': todayCounted,
        'frozeYesterday': frozeYesterday,
        'totalDays': totalDays,
        'streak': streak,
        'freezes': freezes,
        'idle': idle,
        'plates': plates,
        'history': history,
        'placed': placed.map((p) => p.toJson()).toList(),
        'inventory': inventory,
        'uid': uid,
        'style': style,
        'ownStyles': ownStyles,
        'islandName': islandName,
        'reward': reward.map((r) => r.name).toList(),
        'rewardIndex': rewardIndex,
        'rewardDay': rewardDay,
        'rewardEarned': rewardEarned,
        'rewardStreak': rewardStreak,
        'chestDone': chestDone,
        'chestGot': chestGot == null
            ? null
            : {'plates': chestGot!.plates, 'decoration': chestGot!.decoration},
        'bonusDone': bonusDone,
        'openShopOnIsland': openShopOnIsland,
        'nudgedOn': nudgedOn,
        'debugReduceMotion': debugReduceMotion,
        'log': log,
      };

  void restore(Map<String, dynamic> j) {
    T g<T>(String k, T d) => j[k] is T ? j[k] as T : d;
    onboarded = g('onboarded', false);
    locationAlways = g('locationAlways', false);
    motionAllowed = g('motionAllowed', false);
    baseDate = DateTime.tryParse(g('baseDate', '')) ?? DateTime(2026, 12, 1);
    dayIndex = g('dayIndex', 0);
    hour = g('hour', 9);
    steps = g('steps', 0);
    gymMin = g('gymMin', 0);
    bikeMin = g('bikeMin', 0);
    todayCounted = g('todayCounted', false);
    frozeYesterday = g('frozeYesterday', false);
    totalDays = g('totalDays', 0);
    streak = g('streak', 0);
    freezes = g('freezes', 0);
    idle = g('idle', 0);
    plates = g('plates', 0);
    history = List<String>.from(g<List>('history', const []));
    placed = [for (final p in g<List>('placed', const [])) Placed.fromJson(Map<String, dynamic>.from(p as Map))];
    inventory = List<String>.from(g<List>('inventory', const []));
    uid = g('uid', 100);
    style = g('style', 'smeraldo');
    ownStyles = List<String>.from(g<List>('ownStyles', const ['smeraldo']));
    islandName = g('islandName', '');
    reward = [for (final r in g<List>('reward', const [])) RewardStep.values.byName(r as String)];
    rewardIndex = g('rewardIndex', 0);
    rewardDay = g('rewardDay', 0);
    rewardEarned = g('rewardEarned', 0);
    rewardStreak = g('rewardStreak', 0);
    chestDone = g('chestDone', true);
    final cg = j['chestGot'];
    chestGot = cg is Map
        ? (cg['decoration'] != null
            ? ChestResult.decoration(cg['decoration'] as String)
            : ChestResult.plates(cg['plates'] as int))
        : null;
    bonusDone = g('bonusDone', true);
    openShopOnIsland = g('openShopOnIsland', false);
    nudgedOn = Map<String, int>.from(g<Map>('nudgedOn', const {}));
    debugReduceMotion = g('debugReduceMotion', false);
    log = g('log', '');
  }
}

/// Gives every widget below access to the model and rebuilds on change.
class AppScope extends InheritedNotifier<AppModel> {
  const AppScope({super.key, required AppModel model, required super.child}) : super(notifier: model);
  static AppModel of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppModel read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}

/// Reduce motion: system setting or the debug switch.
bool motionOff(BuildContext context) =>
    MediaQuery.of(context).disableAnimations || AppScope.read(context).debugReduceMotion;
