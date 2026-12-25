import 'package:flutter_test/flutter_test.dart';
import 'package:livefitness/core/activity.dart';

void main() {
  final gym = const Gym('node/1', 'Palestra Centro', 45.4642, 9.1900);
  DateTime at(int h, int m, [int s = 0]) => DateTime(2026, 12, 19, h, m, s);

  group('palestra', () {
    test('40 minuti dentro la stessa palestra', () {
      final g = GymTracker();
      expect(g.onFix(at(18, 0), gym), GymEvent.entered);
      for (var m = 2; m <= 40; m += 2) {
        g.onFix(at(18, m), gym);
      }
      expect(g.minutes, 40);
    });

    test('passare davanti non basta', () {
      final g = GymTracker();
      g.onFix(at(18, 0), gym);
      g.onFix(at(18, 1), gym);
      g.onFix(at(18, 3), null);
      g.onFix(at(18, 9), null);
      expect(g.inside, isFalse);
      expect(g.minutes, 3);
    });

    test('fermo in palestra senza posizioni nuove: conta tutto', () {
      // the iPhone sends nothing while you stand still: only the minute
      // check, then the first position outside when you walk away
      final g = GymTracker();
      g.onFix(at(18, 0), gym);
      for (var m = 1; m <= 44; m++) {
        g.onStill(at(18, m));
      }
      expect(g.inside, isTrue, reason: 'nessuna posizione fuori: ancora dentro');
      g.onFix(at(18, 45), null); // walking out
      expect(g.minutes, 45);
      g.onFix(at(18, 51), null);
      expect(g.inside, isFalse);
      expect(g.minutes, 45);
    });

    test('anche senza il controllo al minuto, il silenzio tra due posizioni conta', () {
      final g = GymTracker();
      g.onFix(at(18, 0), gym);
      g.onFix(at(18, 50), null); // app asleep, first position on the way out
      expect(g.minutes, 50);
    });

    test('il GPS che sbanda per poco non chiude la visita', () {
      final g = GymTracker();
      for (var m = 0; m <= 40; m += 2) {
        g.onFix(at(18, m), gym);
      }
      g.onFix(at(18, 42), null); // fuori 2 minuti: ancora dentro
      g.onStill(at(18, 43)); // drifting: no time counted until back inside
      expect(g.inside, isTrue);
      for (var m = 44; m <= 64; m += 2) {
        g.onFix(at(18, m), gym);
      }
      expect(g.minutes, 64);
    });

    test('due visite brevi non si sommano', () {
      final g = GymTracker();
      for (var m = 0; m <= 20; m += 2) {
        g.onFix(at(9, m), gym);
      }
      g.onFix(at(9, 22), null);
      expect(g.onFix(at(9, 28), null), GymEvent.left);
      for (var m = 0; m <= 20; m += 2) {
        g.onFix(at(19, m), gym);
      }
      expect(g.minutes, 22);
    });

    test('silenzio di ore non conta (telefono spento)', () {
      final g = GymTracker();
      g.onFix(at(8, 0), gym);
      g.onFix(at(12, 0), gym);
      expect(g.minutes, 0);
    });

    test('a mezzanotte si riparte da zero', () {
      final g = GymTracker();
      for (var m = 0; m <= 50; m += 2) {
        g.onFix(DateTime(2026, 12, 19, 23, 30).add(Duration(minutes: m)), gym);
      }
      expect(g.minutes, 20); // 00:00..00:20 il giorno dopo
    });

    test('gymAt trova la palestra entro il raggio', () {
      expect(gymAt(45.4642, 9.1900, 10, [gym])?.id, 'node/1');
      expect(gymAt(45.4652, 9.1900, 10, [gym]), isNull); // 111 m
    });
  });

  group('bici', () {
    test('20 minuti sopra i 12 km/h, anche in più tratti', () {
      final b = BikeTracker();
      for (var m = 0; m <= 10; m++) {
        b.onFix(at(8, m), 5, Motion.cycling); // 18 km/h
      }
      b.onFix(at(8, 11), 1, Motion.cycling); // semaforo
      // second ride: the phone says "cycling" only halfway, the first
      // half counts too
      for (var m = 30; m <= 40; m++) {
        b.onFix(at(8, m), 4.5, m == 36 ? Motion.cycling : Motion.unknown);
      }
      expect(b.minutes, 20);
    });

    test('in macchina in città non conta, anche sotto i 45 km/h', () {
      final b = BikeTracker();
      // never "cycling": nothing counts
      for (var m = 0; m <= 30; m++) {
        b.onFix(at(9, m), 7, Motion.unknown); // 25 km/h
      }
      expect(b.minutes, 0);
      // "vehicle" comes late: the ride is thrown away even if "cycling" follows
      for (var m = 40; m <= 60; m++) {
        b.onFix(at(9, m), 6, m == 50 ? Motion.vehicle : m == 55 ? Motion.cycling : Motion.unknown);
      }
      expect(b.minutes, 0);
      // a burst no bike keeps up
      for (var m = 70; m <= 90; m++) {
        b.onFix(at(9, m), m == 80 ? 12 : 6, m == 85 ? Motion.cycling : Motion.unknown);
      }
      expect(b.minutes, 0);
    });

    test('troppo piano, in auto o in treno non conta', () {
      final b = BikeTracker();
      for (var m = 0; m <= 30; m++) {
        b.onFix(at(8, m), 3, Motion.cycling); // 10,8 km/h
      }
      for (var m = 31; m <= 60; m++) {
        b.onFix(at(8, m), 8, Motion.vehicle);
      }
      for (var m = 61; m <= 90; m++) {
        b.onFix(at(8, m), 20, Motion.unknown); // 72 km/h
      }
      expect(b.minutes, 0);
    });
  });

  group('passi da contatore cumulativo', () {
    test('base a mezzanotte e riavvio del telefono', () {
      final s = StepCounterBaseline();
      expect(s.update(at(8, 0), 120000), 0);
      expect(s.update(at(9, 0), 123000), 3000);
      expect(s.update(at(10, 0), 500), 3500, reason: 'riavvio: il contatore riparte');
      expect(s.update(DateTime(2026, 12, 20, 0, 1), 900), 0);
    });
  });

  test('lettura del giorno: si tiene il massimo', () {
    final a = DayReading('2026-12-19', steps: 4000, gymMin: 10);
    a.mergeFrom(DayReading('2026-12-19', steps: 7200, bikeMin: 3));
    expect([a.steps, a.gymMin, a.bikeMin, a.active], [7200, 10, 3, true]);
    a.mergeFrom(DayReading('2026-12-20', steps: 99999));
    expect(a.steps, 7200);
  });

  test('OpenStreetMap: nodi e aree', () {
    final g = parseOverpass({
      'elements': [
        {'type': 'node', 'id': 1, 'lat': 45.0, 'lon': 9.0, 'tags': {'name': 'FitLab'}},
        {'type': 'way', 'id': 2, 'center': {'lat': 45.1, 'lon': 9.1}, 'tags': {}},
        {'type': 'way', 'id': 3, 'tags': {}},
      ]
    });
    expect(g.map((e) => '${e.id} ${e.name} ${e.radius}'), ['node/1 FitLab 60.0', 'way/2 Palestra 90.0']);
  });

  test('giorni tra due date, anche con il cambio d\'ora', () {
    expect(daysBetween(DateTime(2026, 3, 28, 23), DateTime(2026, 3, 30, 1)), 2);
    expect(dayKey(DateTime(2026, 1, 5)), '2026-01-05');
  });
}
