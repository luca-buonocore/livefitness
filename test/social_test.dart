import 'package:livefitness/core/social.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('stato di un amico: fatto oggi, ieri, fermo, nascosto', () {
    const done = PublicDay(day: '2026-12-10', idle: 0, doneToday: true);
    expect(friendStatus(done, '2026-12-10'), FriendStatus.done);
    expect(friendStatus(done, '2026-12-11'), FriendStatus.waiting);
    expect(done.idleOn('2026-12-12'), 1);
    expect(friendStatus(done, '2026-12-12'), FriendStatus.idle);
    expect(friendStatus(done, '2026-12-15'), FriendStatus.hidden, reason: '4 giorni fermi');

    const idle = PublicDay(day: '2026-12-10', idle: 2, doneToday: false);
    expect(idle.idleOn('2026-12-10'), 2);
    expect(idle.idleOn('2026-12-11'), 3);
    expect(friendStatus(idle, '2026-12-12'), FriendStatus.hidden);
  });

  test('codici di invito: niente caratteri che si confondono', () {
    var i = 0;
    final c = newCode((max) => (i++ * 7) % max);
    expect(c.length, 6);
    expect(isCode(c), isTrue);
    expect(cleanCode(' abc-234 '), 'ABC234');
    expect(isCode('ABC0O1'), isFalse);
  });

  test('chiedi di tornare: bloccato per 3 giorni', () {
    final sent = DateTime(2026, 12, 10, 22);
    expect(nudgeDaysLeft(null, sent), 0);
    expect(nudgeDaysLeft(sent, DateTime(2026, 12, 10, 23)), 3);
    expect(nudgeDaysLeft(sent, DateTime(2026, 12, 12, 9)), 1);
    expect(nudgeDaysLeft(sent, DateTime(2026, 12, 13, 0, 1)), 0);
  });
}
