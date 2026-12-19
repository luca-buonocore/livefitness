import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

import 'health_steps.dart';
import 'notify.dart';

enum Grant { granted, denied, blocked }

/// The real system permissions. Location "Always" and motion are required;
/// Health and notifications are optional.
class Permissions {
  static Grant _of(PermissionStatus s) => s.isGranted || s.isLimited
      ? Grant.granted
      : (s.isPermanentlyDenied || s.isRestricted ? Grant.blocked : Grant.denied);

  static Permission get _motion => Platform.isIOS ? Permission.sensors : Permission.activityRecognition;

  static Future<Grant> locationAlways() async => _of(await Permission.locationAlways.status);
  static Future<Grant> motion() async => _of(await _motion.status);
  static Future<Grant> notifications() async => _of(await Permission.notification.status);

  /// "While using" first, then "Always": the systems only allow this order.
  /// On Android 11+ the second step opens the settings page.
  static Future<Grant> requestLocationAlways() async {
    final w = await Permission.locationWhenInUse.request();
    if (!w.isGranted) return _of(w);
    return _of(await Permission.locationAlways.request());
  }

  static Future<Grant> requestMotion() async => _of(await _motion.request());

  static Future<bool> requestNotifications() => Notify.instance.requestPermission();

  static Future<bool> requestHealth() => HealthSteps.instance.request();

  static Future<bool> openSettings() => openAppSettings();
}
