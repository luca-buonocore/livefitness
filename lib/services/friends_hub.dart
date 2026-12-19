import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../core/activity.dart';
import '../core/social.dart';
import '../state/app_model.dart';
import '../state/friends.dart';
import 'cloud.dart';
import 'notify.dart';

/// Real friends: invite code, list with status, nudge, remove and block,
/// push notifications from the server.
class FriendsHub extends ChangeNotifier {
  FriendsHub._();
  static final instance = FriendsHub._();

  Cloud get _cloud => Cloud.instance;

  List<Friend> friends = [];
  bool loading = false;
  AppModel? _model;

  final _profiles = <String, Map<String, dynamic>>{};
  final _links = <String, Map<String, dynamic>>{};
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _linkSub;
  final _profileSubs = <String, StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>>{};
  bool _pushReady = false;

  /// At start: if there is an account, listen to the friends.
  Future<void> start(AppModel m) async {
    _model = m;
    if (_cloud.hasAccount) await _listen();
  }

  String get _today => dayKey(_cloud.now());

  Future<void> _listen() async {
    final u = _cloud.user;
    if (u == null || _linkSub != null) return;
    unawaited(_initPush());
    _linkSub = _cloud.db.collection('private').doc(u.uid).collection('friends').snapshots().listen((s) {
      final ids = <String>{};
      for (final d in s.docs) {
        ids.add(d.id);
        _links[d.id] = d.data();
        _profileSubs[d.id] ??= _cloud.db.collection('profiles').doc(d.id).snapshots().listen((p) {
          if (p.exists) {
            _profiles[p.id] = p.data()!;
          } else {
            _profiles.remove(p.id);
          }
          _rebuild();
        }, onError: (Object e) => debugPrint('profile: $e'));
      }
      for (final gone in _profileSubs.keys.where((k) => !ids.contains(k)).toList()) {
        _profileSubs.remove(gone)?.cancel();
        _profiles.remove(gone);
        _links.remove(gone);
      }
      _rebuild();
    }, onError: (Object e) => debugPrint('friends: $e'));
  }

  void _rebuild() {
    final t = _today;
    friends = [
      for (final e in _profiles.entries)
        Friend.fromProfile(e.key, e.value,
            today: t, nudgedAt: (_links[e.key]?['nudgedAt'] as Timestamp?)?.toDate()),
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    notifyListeners();
  }

  /// Refresh the statuses when the day changes.
  void tick() => _rebuild();

  int nudgeLeft(Friend f) => nudgeDaysLeft(f.nudgedAt, _cloud.now());

  // -------------------------------------------------------------------------

  /// Your invite code; made (with the account) the first time.
  Future<String?> myCode() async {
    final m = _model!;
    final u = await _cloud.ensureAccount();
    if (u == null) return null;
    if (m.inviteCode.isNotEmpty) return m.inviteCode;
    final rnd = Random.secure();
    for (var i = 0; i < 5; i++) {
      final c = newCode(rnd.nextInt);
      try {
        // fails if the code is taken: the rules allow create only
        await _cloud.db.collection('codes').doc(c).set({'uid': u.uid});
        m.setInviteCode(c);
        await _cloud.publish(m);
        await _listen();
        return c;
      } catch (e) {
        debugPrint('code: $e');
      }
    }
    return null;
  }

  String inviteText(String code) =>
      'Ci vediamo sull’isola. Scarica LiveFitness e aggiungimi con il codice $code\n'
      'https://livefitness.web.app/i/$code';

  /// Adds a friend by code. Returns an error message or null.
  Future<String?> add(String code) async {
    final c = cleanCode(code);
    if (!isCode(c)) return 'Il codice ha 6 caratteri.';
    if (c == _model!.inviteCode) return 'Questo è il tuo codice.';
    final u = await _cloud.ensureAccount();
    if (u == null) return 'Serve la connessione a internet.';
    await _cloud.publish(_model!);
    try {
      loading = true;
      notifyListeners();
      await _cloud.fn.httpsCallable('addFriend').call<Map<String, dynamic>>({'code': c});
      await _listen();
      _cloud.log('friend_added');
      return null;
    } on FirebaseFunctionsException catch (e) {
      return switch (e.code) {
        'not-found' => 'Nessuno con questo codice.',
        'already-exists' => 'Siete già amici.',
        'permission-denied' => 'Non si può aggiungere.',
        _ => 'Non riuscito. Riprova tra poco.',
      };
    } catch (_) {
      return 'Non riuscito. Riprova tra poco.';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// "Chiedi a X di tornare". Returns an error message or null.
  Future<String?> nudge(Friend f) async {
    try {
      await _cloud.fn.httpsCallable('nudge').call<void>({'friend': f.id});
      _cloud.log('nudge_sent');
      return null;
    } on FirebaseFunctionsException catch (e) {
      return e.code == 'resource-exhausted' ? 'Di nuovo tra qualche giorno.' : 'Non riuscito. Riprova tra poco.';
    } catch (_) {
      return 'Non riuscito. Riprova tra poco.';
    }
  }

  Future<bool> remove(Friend f, {bool block = false}) async {
    try {
      await _cloud.fn.httpsCallable('removeFriend').call<void>({'friend': f.id, 'block': block});
      _cloud.log(block ? 'friend_blocked' : 'friend_removed');
      return true;
    } catch (e) {
      debugPrint('remove: $e');
      return false;
    }
  }

  /// After the account is deleted.
  Future<void> clear() async {
    await _linkSub?.cancel();
    _linkSub = null;
    for (final s in _profileSubs.values) {
      await s.cancel();
    }
    _profileSubs.clear();
    _profiles.clear();
    _links.clear();
    friends = [];
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // Push: nudges and "X has come back". Android always; iPhone needs the
  // Apple key on Firebase.
  // -------------------------------------------------------------------------

  Future<void> _initPush() async {
    if (_pushReady) return;
    _pushReady = true;
    try {
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission();
      Future<void> save(String? t) async {
        final u = _cloud.user;
        if (u == null || t == null) return;
        await _cloud.db.collection('private').doc(u.uid).set({'token': t}, SetOptions(merge: true));
      }

      // classic FCM tokens: the server sends with the Admin SDK by token
      // ignore: deprecated_member_use
      await save(await fm.getToken());
      // ignore: deprecated_member_use
      fm.onTokenRefresh.listen(save);
      // in front the system shows nothing: show it as a local notification
      FirebaseMessaging.onMessage.listen((msg) {
        final n = msg.notification;
        if (n != null) Notify.instance.friend(n.title ?? 'LiveFitness', n.body ?? '');
      });
    } catch (e) {
      debugPrint('push: $e');
    }
  }
}
