import 'package:flutter_test/flutter_test.dart';
import 'package:livefitness/core/economy.dart';
import 'package:livefitness/state/app_model.dart';

void main() {
  test('giornata rilevata: flusso della ricompensa al giorno 10', () {
    final m = AppModel.memory()..preset(9);
    expect(m.totalDays, 9);
    m.addSteps(3000);
    expect(m.inReward, isFalse);
    m.addSteps(3000); // 6.000 > 5.000
    expect(m.todayCounted, isTrue);
    expect(m.totalDays, 10);
    expect(m.reward, [RewardStep.day, RewardStep.coins, RewardStep.mile, RewardStep.name]);
    expect(m.rewardEarned, 20); // serie 10, ×2
    expect(m.plates, 26 + 20);
    m.rewardNext(); // -> coins
    m.rewardNext(); // -> mile, bonus credited
    expect(m.plates, 26 + 20 + 50);
    m.rewardNext(); // -> name
    expect(m.rewardNext(name: '   '), isFalse, reason: 'nome vuoto non va avanti');
    expect(m.rewardNext(name: 'Kettle Bay'), isTrue);
    expect(m.islandName, 'Kettle Bay');
    expect(m.openShopOnIsland, isTrue, reason: '96 piastre bastano per la torre (60)');
    // more activity the same day does not count twice
    m.gym40();
    expect(m.totalDays, 10);
  });

  test('forziere al giorno 15, apertura con seme fisso', () {
    final m = AppModel.memory()..preset(14);
    m.bike20();
    expect(m.reward, [RewardStep.day, RewardStep.coins, RewardStep.chest]);
    m.rewardNext();
    m.rewardNext();
    final before = m.plates;
    expect(m.rewardNext(), isFalse); // "Apri il forziere"
    expect(m.chestGot, chestRoll(15));
    expect(m.plates, before + chestRoll(15).plates);
    expect(m.rewardNext(), isTrue);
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
    m.gym40();
    expect(m.hidden, isFalse);
    expect(m.totalDays, 10);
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

  test('chiedi di tornare: bloccato per 3 giorni', () {
    final m = AppModel.memory();
    const id = 'sara';
    expect(m.nudgeDaysLeft(id), 0);
    m.nudgedOn[id] = m.dayIndex;
    expect(m.nudgeDaysLeft(id), 3);
    m.nextDay();
    m.nextDay();
    expect(m.nudgeDaysLeft(id), 1);
    m.nextDay();
    expect(m.nudgeDaysLeft(id), 0);
  });
}
