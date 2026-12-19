import '../core/economy.dart';
import 'app_model.dart' show Placed;

enum FriendStatus { done, idle, hidden }

class Friend {
  const Friend(this.id, this.name, this.isle, this.days, this.style, this.status, this.idle, this.seed, this.fill);
  final String id, name, isle;
  final int days;
  final String style;
  final FriendStatus status;
  final int idle;
  final int seed;
  final double fill;

  bool get stopped => status != FriendStatus.done;

  String get line => switch (status) {
        FriendStatus.done => '$days giorni · oggi fatto',
        FriendStatus.idle => '$days giorni · fermo da $idle giorni',
        FriendStatus.hidden => '$days giorni · fermo da $idle, isola nascosta',
      };

  String get statusText => switch (status) {
        FriendStatus.done => '$name ha fatto la sua giornata oggi.',
        FriendStatus.idle => '$name non si allena da $idle giorni. Il suo Bruno sta diventando rosso.',
        FriendStatus.hidden => '$name non si allena da $idle giorni: l’isola resta nascosta finché non torna.',
      };
}

/// Simulated friends (no backend).
const List<Friend> friends = [
  Friend('marta', 'Marta', 'Isola Ferro', 212, 'notte', FriendStatus.done, 0, 7, .5),
  Friend('sara', 'Sara', 'Sarasota', 37, 'neve', FriendStatus.idle, 2, 3, .45),
  Friend('gio', 'Gio', 'Gioland', 64, 'sabbia', FriendStatus.hidden, 5, 11, .45),
];

final Map<String, List<Placed>> _cache = {};

/// A friend's island, generated with a fixed seed: wonders near the
/// centre, then houses and decorations.
List<Placed> friendIsland(Friend f) => _cache.putIfAbsent(f.id, () {
      final r = seededRandom(f.seed * 977);
      final n = islandSide(f.days), o = (gridG - n) ~/ 2;
      final out = <Placed>[];
      final cells = <(int, int, double)>[];
      for (var i = o; i < o + n; i++) {
        for (var j = o; j < o + n; j++) {
          cells.add((i, j, (i - 9.5).abs() + (j - 9.5).abs() + r() * 3));
        }
      }
      cells.sort((a, b) => a.$3.compareTo(b.$3));
      bool free(int u, int v, int foot) =>
          fits(days: f.days, taken: out.map((p) => p.lot), u: u, v: v, foot: foot);
      var k = 0;
      for (final w in wonders.where((w) => w.fromDay <= f.days).toList().reversed) {
        for (final c in cells) {
          if (free(c.$1, c.$2, w.foot)) {
            out.add(Placed('f${k++}', w.key, c.$1, c.$2, w.foot));
            break;
          }
        }
      }
      const pool = ['casa', 'casab', 'casa', 'cubo', 'albero', 'albero', 'cespuglio', 'lampione', 'aiuola', 'panchina'];
      for (final c in cells) {
        if (r() < f.fill && free(c.$1, c.$2, 1)) {
          out.add(Placed('g${k++}', pool[(r() * pool.length).floor()], c.$1, c.$2, 1));
        }
      }
      return out;
    });
