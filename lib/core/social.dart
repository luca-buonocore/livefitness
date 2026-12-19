import 'activity.dart';
import 'economy.dart';

/// What a friend sees of you, and how their state is read back on your
/// phone. Pure logic, no Firebase.
class PublicDay {
  const PublicDay({required this.day, required this.idle, required this.doneToday});

  /// Local day key when the profile was published.
  final String day;

  /// Days without training when it was published.
  final int idle;
  final bool doneToday;

  /// Days without training as of [today].
  int idleOn(String today) {
    final elapsed = daysBetween(DateTime.parse(day), DateTime.parse(today)).clamp(0, 100000);
    return doneToday ? (elapsed - 1).clamp(0, 100000) : idle + elapsed;
  }

  bool doneOn(String today) => doneToday && day == today;
}

enum FriendStatus { done, waiting, idle, hidden }

FriendStatus friendStatus(PublicDay p, String today) {
  if (p.doneOn(today)) return FriendStatus.done;
  final idle = p.idleOn(today);
  if (islandHidden(idle)) return FriendStatus.hidden;
  if (idle >= 1) return FriendStatus.idle;
  return FriendStatus.waiting;
}

/// Invite codes: 6 letters and digits without look-alikes (0/O, 1/I/L).
const inviteAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

String newCode(int Function(int max) rnd, {int length = 6}) =>
    List.generate(length, (_) => inviteAlphabet[rnd(inviteAlphabet.length)]).join();

/// A typed code, cleaned: upper case, no spaces or dashes.
String cleanCode(String s) => s.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');

bool isCode(String s, {int length = 6}) =>
    s.length == length && s.split('').every(inviteAlphabet.contains);

/// The nudge lock: 3 days after the last one.
int nudgeDaysLeft(DateTime? last, DateTime now) {
  if (last == null) return 0;
  final left = 3 - daysBetween(dayOf(last), dayOf(now));
  return left.clamp(0, 3);
}
