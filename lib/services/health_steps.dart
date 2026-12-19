import 'package:flutter/foundation.dart';
import 'package:health/health.dart';

import '../core/activity.dart';

/// Steps of today from Apple Salute (HealthKit) or Health Connect. Also
/// counts the steps of a smartwatch that writes there. When access is not
/// given, the app falls back to the phone's step sensor (see Tracker).
class HealthSteps {
  HealthSteps._();
  static final instance = HealthSteps._();

  final _health = Health();
  bool _configured = false;
  bool authorized = false;

  static const _types = [HealthDataType.STEPS];

  Future<void> _configure() async {
    if (_configured) return;
    await _health.configure();
    _configured = true;
  }

  /// Asks access to steps. Optional: false keeps the step sensor.
  Future<bool> request() async {
    try {
      await _configure();
      if (!await _health.isHealthConnectAvailable()) return false;
      authorized = await _health.requestAuthorization(_types, permissions: const [HealthDataAccess.READ]);
    } catch (e) {
      debugPrint('health: $e');
      authorized = false;
    }
    return authorized;
  }

  Future<bool> check() async {
    try {
      await _configure();
      // iOS never says whether read access was given: try a read instead.
      authorized = (await _health.hasPermissions(_types, permissions: const [HealthDataAccess.READ])) ?? true;
    } catch (_) {
      authorized = false;
    }
    return authorized;
  }

  /// Steps from midnight to now, or null when not available.
  Future<int?> today({DateTime? now}) async {
    if (!authorized) return null;
    try {
      final n = now ?? DateTime.now();
      return await _health.getTotalStepsInInterval(dayOf(n), n);
    } catch (e) {
      debugPrint('health steps: $e');
      return null;
    }
  }
}
