import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../art/bruno.dart';
import '../core/activity.dart';
import '../core/economy.dart';
import '../core/scene.dart' show worryOf;
import 'bruno_lines.dart';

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
enum RewardStep { day, coins, chest, mile, name, widget }

enum Mood { festa, carica, attesa, promemoria, ieri, dramma, nascosta, congelato, ritorno }

class BrunoState {
  const BrunoState(this.mood, this.pose, this.fade, this.line, {this.worry = 0});
  final Mood mood;

  /// In the open day: how far behind the clock the progress is (0 to 1).
  final double worry;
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

  // --- clock: day 0 is the install day, dayIndex counts days since then
  DateTime Function() clock = DateTime.now;
  DateTime baseDate = DateTime(2026, 12, 1);
  int dayIndex = 0;
  int hour = 9;

  // --- sensors, today (filled by the trackers)
  int steps = 0;
  int gymMin = 0;
  int bikeMin = 0;
  bool todayCounted = false;
  bool frozeYesterday = false;

  /// Today was done after at least one stopped day: the biggest party.
  bool cameBack = false;

  // --- counters
  int totalDays = 0;
  int streak = 0;
  int freezes = 0;
  int idle = 0;
  int plates = 0;
  List<String> history = []; // closed days: on, ice, off

  /// What each closed day held: day key → [steps, gym minutes, bike minutes].
  Map<String, List<int>> dayLog = {};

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

  // --- account (anonymous, made only when needed)
  String personName = '';
  String inviteCode = '';
  String shareToken = '';
  bool backupOn = false;

  // --- home screen widget invite, as Duolingo does it
  bool widgetAdded = false;
  int widgetInvites = 0;

  /// Anonymous analytics hook (set by the app; nothing in tests).
  static void Function(String name, Map<String, Object> params)? onEvent;
  void _event(String name, [Map<String, Object> params = const {}]) => onEvent?.call(name, params);

  /// Last thing that happened, for the logs.
  String log = '';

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
      final now = m.clock();
      m.hour = now.hour;
      m.baseDate = dayOf(now);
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

  bool owns(String k) => placed.any((p) => p.k == k) || inventory.contains(k);

  int get stepsMissing => (stepsGoal - steps).clamp(1, stepsGoal);

  BrunoState get bruno {
    final n = totalDays;
    final worry = worryOf(progress, hour.toDouble());
    final vars = BrunoVars(
        days: n,
        next: n + 1,
        idle: idle,
        missing: fmtInt(stepsMissing),
        wonder: _wonderToday(n),
        progress: progress,
        worry: worry,
        hour: hour);
    String say(Mood mood) => brunoLine(mood, dayIndex, vars);
    if (todayCounted && cameBack) return BrunoState(Mood.ritorno, BrunoPose.esulta, 0, say(Mood.ritorno));
    if (todayCounted) return BrunoState(Mood.festa, BrunoPose.esulta, 0, say(Mood.festa));
    if (hidden) return BrunoState(Mood.nascosta, BrunoPose.esausto, .9, say(Mood.nascosta));
    if (idle >= 2) return BrunoState(Mood.dramma, BrunoPose.esausto, .9, say(Mood.dramma));
    if (idle == 1) return BrunoState(Mood.ieri, BrunoPose.deluso, .6, say(Mood.ieri));
    if (frozeYesterday && hour < 20) return BrunoState(Mood.congelato, BrunoPose.felice, .3, say(Mood.congelato));
    if (hour >= 20) return BrunoState(Mood.promemoria, BrunoPose.deluso, .6, say(Mood.promemoria));
    if (hour >= 12 || steps > 0 || gymMin > 0 || bikeMin > 0) {
      // the mood follows the steps against the clock
      final (pose, fade) = progress >= .7 && worry < .2
          ? (BrunoPose.esulta, 0.0)
          : worry < .2
              ? (BrunoPose.felice, 0.0)
              : worry < .55
                  ? (BrunoPose.felice, .3)
                  : (BrunoPose.deluso, .45);
      return BrunoState(Mood.attesa, pose, fade, say(Mood.attesa), worry: worry);
    }
    return BrunoState(Mood.carica, BrunoPose.felice, 0, say(Mood.carica));
  }

  /// Bruno's line for [mood] on another day, for the widget that changes
  /// state by itself at 16, 20 and midnight.
  String lineFor(Mood mood, {int ahead = 0, int? idleDays}) {
    final n = totalDays;
    final vars = BrunoVars(
        days: n,
        next: n + 1,
        idle: idleDays ?? idle,
        missing: fmtInt(ahead == 0 ? stepsMissing : stepsGoal),
        progress: ahead == 0 ? progress : 0,
        hour: hour);
    return brunoLine(mood, dayIndex + ahead, vars);
  }

  String? _wonderToday(int n) {
    final w = todayCounted ? wonderUnlockedOn(n) : null;
    return w == null ? null : _art(w.name);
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
  // Real clock and sensor readings
  // -------------------------------------------------------------------------

  String get todayKey => dayKey(today);

  /// A reading from the trackers. Only today's counts; readings only grow.
  void applyReading(DayReading r) {
    if (r.day != todayKey) return;
    _absorb(r);
    _changed();
  }

  void _absorb(DayReading r) {
    steps = math.max(steps, r.steps);
    gymMin = math.max(gymMin, r.gymMin);
    bikeMin = math.max(bikeMin, r.bikeMin);
    log = 'Oggi: ${fmtInt(steps)} passi, $gymMin min palestra, $bikeMin min bici.';
    if (!todayCounted && activeNow) _commitDay();
  }

  /// Brings the model to [now]: every day that ended since the last call
  /// closes at its midnight, with the last reading the trackers saved for
  /// it. A day that became active while the app was closed shows its
  /// reward flow at the next opening.
  void syncClock({DateTime? now, DayReading? Function(String day)? readingFor}) {
    now ??= clock();
    final target = dayOf(now);
    var guard = 0;
    while (dayOf(today).isBefore(target) && guard++ < 5000) {
      final r = readingFor?.call(todayKey);
      if (r != null) _absorb(r);
      _closeDay();
    }
    hour = now.hour;
    final r = readingFor?.call(todayKey);
    if (r != null) _absorb(r);
    _changed();
  }

  /// Fills in past days the log does not have yet from the trackers'
  /// readings (they keep three weeks): the history shows days from before
  /// the log existed too.
  void backfillDays(Map<String, DayReading> readings) {
    var changed = false;
    for (final r in readings.values) {
      if (r.day.compareTo(todayKey) >= 0 || dayLog.containsKey(r.day)) continue;
      if (r.steps == 0 && r.gymMin == 0 && r.bikeMin == 0) continue;
      dayLog[r.day] = [r.steps, r.gymMin, r.bikeMin];
      changed = true;
    }
    if (changed) _changed();
  }

  /// For today and the next three days: how many days the user will have
  /// been stopped if nothing changes (freezes included). Drives Bruno's
  /// drama notifications.
  List<int> idleProjection() {
    var c = _counters;
    final out = <int>[todayCounted ? 0 : idle];
    if (todayCounted) out.add(0); // tomorrow starts after a day done
    while (out.length < 4) {
      c = applyMissedDay(c).after;
      out.add(c.idle);
    }
    return out;
  }

  /// Day number (1-based) a closed history entry belongs to, by date.
  DateTime dateOfHistory(int i) => baseDate.add(Duration(days: i + (dayIndex - history.length)));

  void _commitDay() {
    cameBack = idle > 0;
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
      if (_inviteWidget(d)) RewardStep.widget,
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
  }

  /// First invite after the first day done; if declined, again at a
  /// milestone, at most twice more.
  bool _inviteWidget(int d) {
    if (widgetAdded) return false;
    if (widgetInvites == 0) return true;
    return widgetInvites < 3 && isMilestone(d);
  }

  /// The widget screen of the reward flow was shown.
  void widgetInviteSeen({required bool added}) {
    _event('widget_invite', {'added': added ? 1 : 0});
    widgetInvites += 1;
    if (added) widgetAdded = true;
    _changed();
  }

  /// The system reports a LiveFitness widget on the home screen.
  void setWidgetAdded(bool v) {
    if (widgetAdded == v) return;
    widgetAdded = v;
    _changed();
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
    cameBack = false;
    if (steps > 0 || gymMin > 0 || bikeMin > 0) dayLog[todayKey] = [steps, gymMin, bikeMin];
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
      } else {
        history.add('off');
        frozeYesterday = false;
        log = hidden
            ? 'Giornata ferma, ${giorni(idle)} fermo: isola nascosta. Il conteggio resta $totalDays.'
            : 'Giornata ferma: serie a $streak (×${formatMult(multiplier(streak))}). Il conteggio resta $totalDays.';
      }
    }
    if (history.length > 5000) history = history.sublist(history.length - 5000);
    if (dayLog.length > 5000) {
      final keys = dayLog.keys.toList()..sort();
      for (final k in keys.take(dayLog.length - 5000)) {
        dayLog.remove(k);
      }
    }
    dayIndex += 1;
    steps = 0;
    gymMin = 0;
    bikeMin = 0;
    todayCounted = false;
  }


  // -------------------------------------------------------------------------
  // Reward flow
  // -------------------------------------------------------------------------

  void openChest() {
    _event('chest_open', {'day': rewardDay});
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
    if (step == RewardStep.widget) widgetInvites += 1;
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
    _event('reward_done', {'day': rewardDay});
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
      _event(wonders.contains(item) ? 'wonder_bought' : 'piece_bought', {'piece': k, 'day': totalDays});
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
  // Account
  // -------------------------------------------------------------------------

  /// The name friends see.
  void setPersonName(String n) {
    final t = n.trim();
    personName = t.length > 20 ? t.substring(0, 20) : t;
    _changed();
  }

  void setInviteCode(String c) {
    inviteCode = c;
    _changed();
  }

  void setShareToken(String t) {
    shareToken = t;
    _changed();
  }

  void setBackup(bool on) {
    backupOn = on;
    _changed();
  }

  /// The account was deleted: the island stays on the phone.
  void forgetAccount() {
    inviteCode = '';
    shareToken = '';
    backupOn = false;
    _changed();
  }

  /// A backup restored from the server replaces everything on this phone.
  void restoreBackup(Map<String, dynamic> j) {
    restore(j);
    _changed();
  }

  // -------------------------------------------------------------------------
  // Data
  // -------------------------------------------------------------------------

  /// Wipes everything on this phone and starts from day 0.
  void reset() {
    final fresh = AppModel.memory();
    restore(fresh.toJson());
    final now = clock();
    baseDate = dayOf(now);
    hour = now.hour;
    _changed();
  }

  static List<Placed> _starter() => [
        ['casa', 8, 8], ['casab', 10, 8], ['albero', 7, 7], ['albero', 11, 11],
        ['cubo', 12, 8], ['panchina', 8, 11], ['aiuola', 11, 12], ['cespuglio', 7, 9],
      ].asMap().entries.map((e) => Placed('s${e.key}', e.value[0] as String, e.value[1] as int, e.value[2] as int, 1)).toList();

  /// Test states: day 0 / 9 / 14 / 99.
  @visibleForTesting
  void preset(int d) {
    final (ob, loc, mot) = (onboarded, locationAlways, motionAllowed);
    reset();
    onboarded = ob;
    locationAlways = loc;
    motionAllowed = mot;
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
    baseDate = dayOf(clock()).subtract(Duration(days: dayIndex));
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
        'cameBack': cameBack,
        'totalDays': totalDays,
        'streak': streak,
        'freezes': freezes,
        'idle': idle,
        'personName': personName,
        'inviteCode': inviteCode,
        'shareToken': shareToken,
        'backupOn': backupOn,
        'plates': plates,
        'history': history,
        'dayLog': dayLog,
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
        'widgetAdded': widgetAdded,
        'widgetInvites': widgetInvites,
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
    cameBack = g('cameBack', false);
    totalDays = g('totalDays', 0);
    streak = g('streak', 0);
    freezes = g('freezes', 0);
    idle = g('idle', 0);
    personName = g('personName', '');
    inviteCode = g('inviteCode', '');
    shareToken = g('shareToken', '');
    backupOn = g('backupOn', false);
    plates = g('plates', 0);
    history = List<String>.from(g<List>('history', const []));
    dayLog = {
      for (final e in g<Map>('dayLog', const {}).entries)
        e.key as String: [for (final v in e.value as List) (v as num).toInt()],
    };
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
    widgetAdded = g('widgetAdded', false);
    widgetInvites = g('widgetInvites', 0);
    log = g('log', '');
  }
}

/// Gives every widget below access to the model and rebuilds on change.
class AppScope extends InheritedNotifier<AppModel> {
  const AppScope({super.key, required AppModel model, required super.child}) : super(notifier: model);
  static AppModel of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppModel read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
