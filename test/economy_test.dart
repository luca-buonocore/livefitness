import 'package:flutter_test/flutter_test.dart';
import 'package:livefitness/core/economy.dart';

void main() {
  group('giornata attiva', () {
    test('basta una delle tre, e valgono uguale', () {
      expect(isActiveDay(steps: 6999, gymMin: 0, bikeMin: 0), isFalse, reason: 'servono 7.000 passi');
      expect(isActiveDay(steps: 7000, gymMin: 0, bikeMin: 0), isTrue);
      expect(isActiveDay(steps: 0, gymMin: 39, bikeMin: 0), isFalse);
      expect(isActiveDay(steps: 0, gymMin: 40, bikeMin: 0), isTrue);
      expect(isActiveDay(steps: 0, gymMin: 0, bikeMin: 19), isFalse);
      expect(isActiveDay(steps: 0, gymMin: 0, bikeMin: 20), isTrue);
    });
  });

  group('moltiplicatore', () {
    test('gradini 0-2, 3, 7, 30', () {
      expect([0, 1, 2].map(multiplier), everyElement(1));
      expect(multiplier(3), 1.5);
      expect(multiplier(6), 1.5);
      expect(multiplier(7), 2);
      expect(multiplier(29), 2);
      expect(multiplier(30), 3);
      expect(multiplier(400), 3);
    });

    test('piastre del giorno = round(10 × M)', () {
      expect(dailyPlates(1), 10);
      expect(dailyPlates(3), 15);
      expect(dailyPlates(9), 20);
      expect(dailyPlates(30), 30);
    });

    test('un giorno saltato scende di un gradino, all’inizio del precedente', () {
      expect(streakAfterMiss(2), 0);
      expect(streakAfterMiss(5), 0);
      expect(streakAfterMiss(9), 3);
      expect(streakAfterMiss(45), 7);
      // non torna mai a zero in un colpo dall'alto
      expect(streakAfterMiss(streakAfterMiss(45)), 3);
      expect(streakAfterMiss(streakAfterMiss(streakAfterMiss(45))), 0);
    });

    test('quanto manca al gradino dopo', () {
      expect(daysToNextLevel(0), 3);
      expect(daysToNextLevel(9), 21);
      expect(daysToNextLevel(30), isNull);
      expect(formatMult(1.5), '1,5');
      expect(formatMult(2), '2');
    });
  });

  group('congelamenti', () {
    test('uno ogni 7 giorni di allenamento totali, massimo 2', () {
      expect(freezesAfterActiveDay(totalDays: 6, freezes: 0), 0);
      expect(freezesAfterActiveDay(totalDays: 7, freezes: 0), 1);
      expect(freezesAfterActiveDay(totalDays: 14, freezes: 1), 2);
      expect(freezesAfterActiveDay(totalDays: 21, freezes: 2), 2);
    });

    test('il congelamento tiene serie, gradino e isola', () {
      const c = DayCounters(totalDays: 40, streak: 12, freezes: 1, idle: 0, plates: 5);
      final r = applyMissedDay(c);
      expect(r.outcome, MissOutcome.frozen);
      expect(r.after.streak, 12);
      expect(r.after.idle, 0);
      expect(r.after.freezes, 0);
      expect(r.after.totalDays, 40);
    });

    test('senza congelamento la serie scende, il totale resta', () {
      const c = DayCounters(totalDays: 40, streak: 12, freezes: 0, idle: 0, plates: 5);
      final r = applyMissedDay(c);
      expect(r.outcome, MissOutcome.dropped);
      expect(r.after.streak, 3);
      expect(r.after.idle, 1);
      expect(r.after.totalDays, 40);
      expect(r.after.plates, 5);
    });

    test('isola nascosta dopo 4 giorni fermo, poi torna', () {
      var c = const DayCounters(totalDays: 20, streak: 20, freezes: 0, idle: 0, plates: 0);
      for (var i = 0; i < 3; i++) {
        c = applyMissedDay(c).after;
      }
      expect(islandHidden(c.idle), isFalse);
      c = applyMissedDay(c).after;
      expect(islandHidden(c.idle), isTrue);
      expect(c.totalDays, 20);
      c = applyActiveDay(c).after;
      expect(islandHidden(c.idle), isFalse);
      expect(c.totalDays, 21);
    });
  });

  group('giornata attiva applicata', () {
    test('numero, serie, piastre e congelamento', () {
      const c = DayCounters(totalDays: 6, streak: 6, freezes: 0, idle: 2, plates: 0);
      final r = applyActiveDay(c);
      expect(r.after.totalDays, 7);
      expect(r.after.streak, 7);
      expect(r.earned, 20);
      expect(r.after.plates, 20);
      expect(r.freezeEarned, isTrue);
      expect(r.after.idle, 0);
    });
  });

  group('bonus ai traguardi', () {
    test('+50 ogni 10, +300 ai 100, +1000 al 1000', () {
      expect(milestoneBonus(9), 0);
      expect(milestoneBonus(10), 50);
      expect(milestoneBonus(90), 50);
      expect(milestoneBonus(100), 300);
      expect(milestoneBonus(200), 300);
      expect(milestoneBonus(1000), 1000);
      expect(milestoneBonus(0), 0);
    });
  });

  group('forzieri', () {
    test('nei giorni che finiscono per 5', () {
      expect([5, 15, 25, 105].every(hasChest), isTrue);
      expect([0, 4, 10, 16].any(hasChest), isFalse);
    });

    test('stesso generatore del prototipo (mulberry32)', () {
      final r = seededRandom(42);
      expect(r(), closeTo(0.6011037519201636, 1e-12));
      expect(r(), closeTo(0.44829055899754167, 1e-12));
      expect(r(), closeTo(0.8524657934904099, 1e-12));
    });

    test('seme fisso legato al giorno: sempre gli stessi risultati', () {
      const expected = {
        5: ChestResult.plates(17),
        15: ChestResult.plates(28),
        25: ChestResult.plates(13),
        35: ChestResult.plates(10),
        65: ChestResult.decoration('manubrio'),
        75: ChestResult.plates(34),
        995: ChestResult.decoration('bandiera'),
      };
      expected.forEach((day, res) => expect(chestRoll(day), res, reason: 'giorno $day'));
      expect(chestRoll(15), chestRoll(15));
    });

    test('contenuto: decorazione o da 10 a 40 piastre, ~25% decorazioni', () {
      var deco = 0;
      for (var d = 5; d < 50000; d += 10) {
        final c = chestRoll(d);
        if (c.isDecoration) {
          deco++;
          expect(decorations.map((e) => e.key), contains(c.decoration));
        } else {
          expect(c.plates, inInclusiveRange(10, 40));
        }
      }
      expect(deco / 5000, closeTo(.25, .03));
    });
  });

  group('prezzi e negozio', () {
    test('listino', () {
      expect({for (final d in decorations) d.key: d.price},
          {'cespuglio': 3, 'albero': 4, 'aiuola': 5, 'bandiera': 5, 'panchina': 6, 'lampione': 8, 'manubrio': 8,
            'vasi': 5, 'palma': 6, 'bici': 7, 'kettlebell': 9});
      expect({for (final h in houses) h.key: h.price}, {'casa': 10, 'casab': 10, 'cubo': 25});
      expect(catalog['casa']!.price, basePlates, reason: 'una casa semplice = un giorno');
      expect(wonders.map((w) => [w.fromDay, w.price, w.foot]).toList(), [
        [10, 60, 1], [20, 120, 2], [30, 80, 1], [40, 120, 2], [50, 120, 2], [60, 90, 1],
        [70, 150, 2], [80, 180, 2], [90, 200, 2], [100, 500, 3],
        [150, 250, 2], [200, 300, 2], [300, 350, 2], [360, 360, 1], [500, 450, 2], [1000, 3000, 5],
      ]);
      expect(islandStyles.map((s) => s.price), [0, 120, 150, 150]);
    });

    test('meraviglie: sbloccate per giorno, comprate con le piastre', () {
      final torre = catalog['torre']!;
      expect(canBuy(item: torre, plates: 100, day: 9), isFalse);
      expect(canBuy(item: torre, plates: 59, day: 10), isFalse);
      expect(canBuy(item: torre, plates: 60, day: 10), isTrue);
      expect(canBuy(item: torre, plates: 60, day: 10, owned: true), isFalse);
      expect(wonderUnlockedOn(100)!.key, 'castello');
      expect(nextWonder(14)!.key, 'palestra');
    });

    test('quelle già tue vanno in fondo', () {
      final list = wondersForShop((k) => k == 'torre' || k == 'palestra');
      expect(list.first.key, 'bruno');
      expect(list.sublist(list.length - 2).map((w) => w.key), ['torre', 'palestra']);
    });
  });

  group('geometria', () {
    test('lato dell’isola', () {
      final cases = {0: 6, 9: 6, 10: 8, 24: 8, 25: 10, 45: 12, 70: 14, 99: 14, 100: 16, 150: 18, 250: 20, 1000: 20};
      cases.forEach((d, n) => expect(islandSide(d), n, reason: 'giorno $d'));
      expect(islandOffset(0), 7);
    });

    test('da griglia a schermo e ritorno', () {
      expect(gridX(9, 10), 20 * 28 - 28);
      expect(gridY(9, 10), 330 + 19 * 14);
      // centre of tile (u, v) maps back to (u, v)
      for (final (u, v) in [(9, 10), (0, 0), (19, 7)]) {
        final g = worldToGrid(gridX(u, v), gridTop + (u + v + 1) * tileH);
        expect(g.u, closeTo(u, 1e-9));
        expect(g.v, closeTo(v, 1e-9));
      }
    });

    test('un pezzo non ci sta su strade, fuori dall’isola o sopra un altro', () {
      expect(isRoad(9, 3), isTrue);
      expect(isRoad(3, 10), isTrue);
      expect(isRoad(9, 10), isTrue); // piazza
      expect(fits(days: 0, taken: const [], u: 8, v: 8, foot: 1), isTrue);
      expect(fits(days: 0, taken: const [], u: 6, v: 8, foot: 1), isFalse, reason: 'fuori dal 6×6');
      expect(fits(days: 0, taken: const [Lot(8, 8, 1)], u: 8, v: 8, foot: 1), isFalse);
      expect(fits(days: 99, taken: const [], u: 3, v: 11, foot: 2), isTrue);
      expect(fits(days: 99, taken: const [], u: 4, v: 11, foot: 2), isFalse, reason: 'tocca la strada u=5');
    });
  });
}
