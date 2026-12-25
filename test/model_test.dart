import 'package:flutter_test/flutter_test.dart';
import 'package:livefitness/core/activity.dart';
import 'package:livefitness/core/economy.dart';
import 'package:livefitness/state/app_model.dart';

void main() {
  test('giornata rilevata: flusso della ricompensa al giorno 10', () {
    final m = AppModel.memory()..preset(9);
    expect(m.totalDays, 9);
    addSteps(m, 4000);
    expect(m.inReward, isFalse);
    addSteps(m, 2999); // 6.999: ancora no
    expect(m.inReward, isFalse);
    addSteps(m, 1); // 7.000
    expect(m.todayCounted, isTrue);
    expect(m.totalDays, 10);
    expect(m.reward, [RewardStep.day, RewardStep.coins, RewardStep.mile, RewardStep.name, RewardStep.widget]);
    expect(m.rewardEarned, 20); // serie 10, ×2
    expect(m.plates, 26 + 20);
    m.rewardNext(); // -> coins
    m.rewardNext(); // -> mile, bonus credited
    expect(m.plates, 26 + 20 + 50);
    m.rewardNext(); // -> name
    expect(m.rewardNext(name: '   '), isFalse, reason: 'nome vuoto non va avanti');
    expect(m.rewardNext(name: 'Kettle Bay'), isFalse); // -> widget
    expect(m.islandName, 'Kettle Bay');
    expect(m.rewardNext(), isTrue);
    expect(m.widgetInvites, 1);
    expect(m.openShopOnIsland, isTrue, reason: '96 piastre bastano per la torre (60)');
    // more activity the same day does not count twice
    gym40(m);
    expect(m.totalDays, 10);
  });

  test('forziere al giorno 15, apertura con seme fisso', () {
    final m = AppModel.memory()..preset(14);
    m.setWidgetAdded(true);
    bike20(m);
    expect(m.reward, [RewardStep.day, RewardStep.coins, RewardStep.chest]);
    m.rewardNext();
    m.rewardNext();
    final before = m.plates;
    expect(m.rewardNext(), isFalse); // "Apri il forziere"
    expect(m.chestGot, chestRoll(15));
    expect(m.plates, before + chestRoll(15).plates);
    expect(m.rewardNext(), isTrue);
  });

  test('invito al widget: subito dopo il primo giorno, poi solo ai traguardi, al massimo 3 volte', () {
    final m = AppModel.memory()..preset(0);
    gym40(m);
    expect(m.reward.last, RewardStep.widget);
    while (!m.rewardNext()) {}
    expect(m.widgetInvites, 1);
    m.syncClock(now: m.clock().add(const Duration(days: 1)), readingFor: (_) => null);
    gym40(m);
    expect(m.reward.contains(RewardStep.widget), isFalse, reason: 'giorno 2 non è un traguardo');
  });

  test('salta un giorno: congelamento, poi discesa di gradino, numero fermo', () {
    final m = AppModel.memory()..preset(14); // serie 14, 2 congelamenti
    m.skipDay();
    expect(m.freezes, 1);
    expect(m.streak, 14);
    expect(m.history.last, 'ice');
    m.skipDay();
    m.skipDay();
    expect(m.freezes, 0);
    expect(m.streak, 3, reason: 'da ×2 (14) scende all’inizio del gradino prima, ×1,5');
    expect(m.totalDays, 14);
    expect(m.history.sublist(m.history.length - 3), ['ice', 'ice', 'off']);
  });

  test('isola nascosta dopo 4 giorni, torna con un giorno attivo', () {
    final m = AppModel.memory()..preset(9); // 1 congelamento
    for (var i = 0; i < 5; i++) {
      m.nextDay();
    }
    expect(m.idle, 4);
    expect(m.hidden, isTrue);
    expect(m.totalDays, 9);
    expect(m.bruno.mood, Mood.nascosta);
    gym40(m);
    expect(m.hidden, isFalse);
    expect(m.totalDays, 10);
    expect(m.bruno.mood, Mood.ritorno, reason: 'tornare è la festa più grande');
    m.nextDay();
    gym40(m);
    expect(m.bruno.mood, Mood.festa);
  });

  test('stato salvato e ripreso', () {
    final m = AppModel.memory()..preset(99);
    m.useStyle('sabbia');
    final copy = AppModel.memory()..restore(m.toJson());
    expect(copy.totalDays, 99);
    expect(copy.style, 'sabbia');
    expect(copy.plates, 214 - 120);
    expect(copy.placed.length, m.placed.length);
    expect(copy.islandName, 'Piastralandia');
  });

  test('sposta: se non ci sta torna al suo posto; riponi e rimetti gratis', () {
    final m = AppModel.memory()..preset(9);
    final p = m.placed.first;
    final (u, v) = (p.u, p.v);
    expect(m.moveTo(p.id, 9, 8), isFalse, reason: 'strada');
    expect((p.u, p.v), (u, v));
    m.stow(p.id);
    expect(m.inventory, contains(p.k));
    final plates = m.plates;
    final id = m.place(p.k, u, v, fromInventory: m.inventory.indexOf(p.k));
    expect(id, isNotNull);
    expect(m.plates, plates);
  });

  test('account: nome, codice e backup restano salvati', () {
    final m = AppModel.memory()
      ..setPersonName('  Luca  ')
      ..setInviteCode('ABC234')
      ..setBackup(true);
    final r = AppModel.memory()..restore(m.toJson());
    expect(r.personName, 'Luca');
    expect(r.inviteCode, 'ABC234');
    expect(r.backupOn, isTrue);
    r.forgetAccount();
    expect(r.inviteCode, isEmpty);
    expect(r.backupOn, isFalse);
  });

  test('Bruno: l’umore segue i passi contro l’orologio, la frase il progresso', () {
    final m = AppModel.memory()..preset(9);
    m.hour = 11;
    addSteps(m, 3000);
    expect(m.bruno.mood, Mood.attesa);
    expect(m.bruno.fade, 0, reason: 'alle 11 con 3.000 passi si è in orario');
    m.hour = 18;
    expect(m.bruno.pose.name, 'deluso', reason: 'alle 18 con 3.000 passi si è indietro');
    expect(m.bruno.worry, greaterThan(.5));
    // a walk round the block only when it really is one
    final far = AppModel.memory()..preset(9);
    far.hour = 13;
    addSteps(far, 20);
    for (var d = 0; d < 8; d++) {
      far.dayIndex = d;
      expect(far.bruno.line, isNot(contains('isolato')));
    }
    addSteps(far, 5500);
    final lines = {for (var d = 0; d < 8; d++) (far..dayIndex = d).bruno.line};
    expect(lines.any((l) => l.contains('isolato')), isTrue);
  });

  test('storico: ogni giorno chiuso tiene passi, palestra e bici', () {
    final m = AppModel.memory();
    var now = DateTime(2026, 12, 18, 10);
    m.clock = () => now;
    m.baseDate = DateTime(2026, 12, 18);
    m.applyReading(DayReading(m.todayKey, steps: 3100, gymMin: 45));
    now = DateTime(2026, 12, 19, 10);
    m.syncClock(now: now);
    expect(m.dayLog['2026-12-18'], [3100, 45, 0]);
    // giorni passati presi dalle letture dei sensori, senza sovrascrivere
    m.backfillDays({
      '2026-12-17': DayReading('2026-12-17', steps: 5000, bikeMin: 22),
      '2026-12-18': DayReading('2026-12-18', steps: 1),
      '2026-12-19': DayReading('2026-12-19', steps: 900),
    });
    expect(m.dayLog['2026-12-17'], [5000, 0, 22]);
    expect(m.dayLog['2026-12-18'], [3100, 45, 0]);
    expect(m.dayLog.containsKey('2026-12-19'), isFalse);
    final back = AppModel.memory()..restore(m.toJson());
    expect(back.dayLog, m.dayLog);
  });
}

void addSteps(AppModel m, int n) => m.applyReading(DayReading(m.todayKey, steps: m.steps + n));
void gym40(AppModel m) => m.applyReading(DayReading(m.todayKey, gymMin: 40));
void bike20(AppModel m) => m.applyReading(DayReading(m.todayKey, bikeMin: 20));
