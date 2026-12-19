import '../core/social.dart';
import 'app_model.dart' show Placed;

export '../core/social.dart' show FriendStatus;

/// A friend as their profile reads on this phone.
class Friend {
  Friend({
    required this.id,
    required this.name,
    required this.isle,
    required this.days,
    required this.style,
    required this.placed,
    required this.pub,
    required this.today,
    this.nudgedAt,
  });

  final String id, name, isle, style;
  final int days;
  final List<Placed> placed;
  final PublicDay pub;
  final String today;
  final DateTime? nudgedAt;

  factory Friend.fromProfile(String id, Map<String, dynamic> j, {required String today, DateTime? nudgedAt}) => Friend(
        id: id,
        name: (j['name'] as String?)?.trim().isNotEmpty == true ? j['name'] as String : 'Un amico',
        isle: (j['isle'] as String?) ?? '',
        days: (j['days'] as num?)?.toInt() ?? 0,
        style: (j['style'] as String?) ?? 'smeraldo',
        placed: [
          for (final p in (j['placed'] as List? ?? const []))
            if (p is Map) Placed.fromJson(Map<String, dynamic>.from(p)),
        ],
        pub: PublicDay(
          day: (j['day'] as String?) ?? today,
          idle: (j['idle'] as num?)?.toInt() ?? 0,
          doneToday: j['doneToday'] == true,
        ),
        today: today,
        nudgedAt: nudgedAt,
      );

  FriendStatus get status => friendStatus(pub, today);
  int get idle => pub.idleOn(today);
  bool get stopped => status == FriendStatus.idle || status == FriendStatus.hidden;

  String get title => isle.isEmpty ? name : '$name · $isle';

  String get line => switch (status) {
        FriendStatus.done => '$days giorni · oggi fatto',
        FriendStatus.waiting => '$days giorni · oggi non ancora',
        FriendStatus.idle => '$days giorni · fermo da ${_g(idle)}',
        FriendStatus.hidden => '$days giorni · fermo da ${_g(idle)}, isola nascosta',
      };

  String get statusText => switch (status) {
        FriendStatus.done => '$name ha fatto la sua giornata oggi.',
        FriendStatus.waiting => '$name: ieri giornata fatta, oggi non ancora.',
        FriendStatus.idle => '$name non si allena da ${_g(idle)}. Il suo Bruno sta diventando rosso.',
        FriendStatus.hidden => '$name non si allena da ${_g(idle)}: l’isola resta nascosta finché non torna.',
      };

  static String _g(int n) => n == 1 ? '1 giorno' : '$n giorni';
}
