import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../core/activity.dart';
import '../core/social.dart';
import '../state/app_model.dart';

/// Firebase: anonymous account (made only when needed), public profile,
/// backup, server time, analytics and crash reports. The app works
/// without it: every call fails quietly when Firebase is not there.
class Cloud {
  Cloud._();
  static final instance = Cloud._();

  bool ready = false;
  Duration _offset = Duration.zero;
  DateTime? _offsetAt;
  String _lastProfile = '';
  String _lastBackup = '';
  DateTime? _lastBackupAt;

  FirebaseFirestore get db => FirebaseFirestore.instance;
  FirebaseFunctions get fn => FirebaseFunctions.instanceFor(region: 'europe-west1');
  User? get user => ready ? FirebaseAuth.instance.currentUser : null;
  bool get hasAccount => user != null;

  /// iOS builds made on GitHub get the config as --dart-define values
  /// (the plist is not in the public repo); Android reads google-services.json.
  static const _apiKey = String.fromEnvironment('FB_API_KEY');

  FirebaseOptions? get _definedOptions => _apiKey.isEmpty
      ? null
      : const FirebaseOptions(
          apiKey: _apiKey,
          appId: String.fromEnvironment('FB_APP_ID'),
          messagingSenderId: String.fromEnvironment('FB_SENDER_ID'),
          projectId: String.fromEnvironment('FB_PROJECT_ID'),
          storageBucket: String.fromEnvironment('FB_BUCKET'),
          iosBundleId: String.fromEnvironment('FB_BUNDLE_ID'),
        );

  Future<void> init() async {
    try {
      await Firebase.initializeApp(options: _definedOptions);
      ready = true;
    } catch (e) {
      debugPrint('firebase: $e');
      return;
    }
    // crashes: Flutter errors and the ones outside Flutter
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(!kDebugMode);
  }

  /// The account is anonymous and is made the first time it is needed:
  /// a friend, the backup.
  Future<User?> ensureAccount() async {
    if (!ready) return null;
    final u = FirebaseAuth.instance.currentUser;
    if (u != null) return u;
    try {
      final c = await FirebaseAuth.instance.signInAnonymously();
      log('account_created');
      return c.user;
    } catch (e) {
      debugPrint('auth: $e');
      return null;
    }
  }

  // -------------------------------------------------------------------------
  // Server time: the day closes by the server's clock, so moving the phone's
  // clock changes nothing.
  // -------------------------------------------------------------------------

  DateTime now() => DateTime.now().add(_offset);

  Future<void> syncTime() async {
    if (!ready) return;
    if (_offsetAt != null && DateTime.now().difference(_offsetAt!) < const Duration(hours: 1)) return;
    try {
      final t0 = DateTime.now();
      final r = await fn.httpsCallable('now').call<Map<String, dynamic>>();
      final t1 = DateTime.now();
      final server = DateTime.fromMillisecondsSinceEpoch((r.data['ms'] as num).toInt());
      final mid = t0.add(t1.difference(t0) ~/ 2);
      final off = server.difference(mid);
      // under two minutes is network noise
      _offset = off.abs() < const Duration(minutes: 2) ? Duration.zero : off;
      _offsetAt = t1;
      if (_offset != Duration.zero) log('clock_skew', {'minutes': _offset.inMinutes});
    } catch (e) {
      debugPrint('time: $e');
    }
  }

  // -------------------------------------------------------------------------
  // Profile (what friends see) and backup
  // -------------------------------------------------------------------------

  static String lastActiveDay(AppModel m) {
    if (m.todayCounted) return m.todayKey;
    for (var i = m.history.length - 1; i >= 0; i--) {
      if (m.history[i] == 'on') return dayKey(m.dateOfHistory(i));
    }
    return '';
  }

  Map<String, dynamic> profileOf(AppModel m) => {
        'name': m.personName,
        'isle': m.islandName,
        'days': m.totalDays,
        'style': m.style,
        'placed': m.placed.map((p) => p.toJson()).toList(),
        'day': m.todayKey,
        'idle': m.idle,
        'doneToday': m.todayCounted,
      };

  /// Sends the profile when it changed, and the backup at most every 10 min.
  Future<void> publish(AppModel m) async {
    final u = user;
    if (u == null) return;
    try {
      final p = profileOf(m);
      final key = jsonEncode(p);
      if (key != _lastProfile) {
        await db.collection('profiles').doc(u.uid).set({...p, 'updatedAt': FieldValue.serverTimestamp()});
        if (m.shareToken.isNotEmpty) {
          await db.collection('shares').doc(m.shareToken).set({...p, 'uid': u.uid, 'updatedAt': FieldValue.serverTimestamp()});
        }
        _lastProfile = key;
      }
      if (m.backupOn) {
        final state = jsonEncode(m.toJson());
        final due = _lastBackupAt == null || DateTime.now().difference(_lastBackupAt!) > const Duration(minutes: 10);
        if (state != _lastBackup && due) {
          await db.collection('private').doc(u.uid).set(
              {'state': state, 'backupAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
          _lastBackup = state;
          _lastBackupAt = DateTime.now();
        }
      }
    } catch (e) {
      debugPrint('publish: $e');
    }
  }

  /// Turns the backup on and returns the recovery code to write down.
  Future<String?> enableBackup(AppModel m) async {
    final u = await ensureAccount();
    if (u == null) return null;
    final rnd = Random.secure();
    final code = newCode(rnd.nextInt, length: 12);
    try {
      await db.collection('private').doc(u.uid).set({
        'recovery': _hash(code),
        'state': jsonEncode(m.toJson()),
        'backupAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      m.setBackup(true);
      _lastProfile = '';
      await publish(m);
      log('backup_on');
      return code;
    } catch (e) {
      debugPrint('backup: $e');
      return null;
    }
  }

  /// Restores a backup from its recovery code: account, island, friends.
  /// Returns the saved state, or an error message.
  Future<(Map<String, dynamic>?, String?)> restore(String code) async {
    final c = cleanCode(code);
    if (!isCode(c, length: 12)) return (null, 'Il codice ha 12 caratteri.');
    final u = await ensureAccount();
    if (u == null) return (null, 'Serve la connessione a internet.');
    try {
      final r = await fn.httpsCallable('claimBackup').call<Map<String, dynamic>>({'hash': _hash(c)});
      final state = r.data['state'] as String?;
      if (state == null) return (null, 'Nessun backup con questo codice.');
      log('backup_restored');
      return (jsonDecode(state) as Map<String, dynamic>, null);
    } on FirebaseFunctionsException catch (e) {
      return (null, e.code == 'not-found' ? 'Nessun backup con questo codice.' : 'Non riuscito. Riprova tra poco.');
    } catch (_) {
      return (null, 'Non riuscito. Riprova tra poco.');
    }
  }

  static String _hash(String code) => sha256.convert(utf8.encode('livefitness:$code')).toString();

  /// A link to see your island, read only.
  Future<String?> shareLink(AppModel m) async {
    final u = await ensureAccount();
    if (u == null) return null;
    if (m.shareToken.isEmpty) m.setShareToken(newCode(Random.secure().nextInt, length: 10));
    _lastProfile = '';
    await publish(m);
    log('island_shared');
    return 'https://livefitness.web.app/s/${m.shareToken}';
  }

  /// Deletes the account and everything on the server. The phone keeps its
  /// island until the user resets it.
  Future<bool> deleteAccount(AppModel m) async {
    if (user == null) return true;
    try {
      await fn.httpsCallable('deleteAccount').call<void>();
      await FirebaseAuth.instance.signOut();
      m.forgetAccount();
      _lastProfile = '';
      _lastBackup = '';
      return true;
    } catch (e) {
      debugPrint('delete: $e');
      return false;
    }
  }

  // -------------------------------------------------------------------------
  // Analytics: anonymous events for the PRD metrics, no user id
  // -------------------------------------------------------------------------

  void log(String name, [Map<String, Object>? params]) {
    if (!ready) return;
    unawaited(FirebaseAnalytics.instance.logEvent(name: name, parameters: params).catchError((Object _) {}));
  }
}
