import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';

import '../art/bruno.dart';
import '../core/economy.dart';
import '../state/app_model.dart';

/// Sends the day to the home screen widget (Android) and to the home and
/// lock screen widgets (iOS, through the shared app group).
class WidgetSync {
  static const appGroup = 'group.com.live.livefitness';
  static const androidName = 'LiveFitnessWidgetProvider';
  static const iosName = 'LiveFitnessWidget';

  static String _lastPose = '';

  static Future<void> update(AppModel m) async {
    if (!(Platform.isAndroid || Platform.isIOS)) return;
    try {
      if (Platform.isIOS) await HomeWidget.setAppGroupId(appGroup);
      final b = m.bruno;
      final progress = m.todayCounted
          ? 'Giornata fatta'
          : m.gymMin > 0 && m.gymMin * stepsGoal ~/ gymGoalMin > m.steps
              ? '${m.gymMin} di $gymGoalMin min in palestra'
              : '${fmtInt(m.steps)} di ${fmtInt(stepsGoal)} passi';
      await HomeWidget.saveWidgetData<int>('days', m.totalDays);
      await HomeWidget.saveWidgetData<String>('label', m.totalDays == 1 ? 'giorno di allenamento' : 'giorni di allenamento');
      await HomeWidget.saveWidgetData<String>('line', b.line);
      await HomeWidget.saveWidgetData<String>('progress', progress);
      await HomeWidget.saveWidgetData<int>('missing', m.todayCounted ? 0 : m.stepsMissing);
      await HomeWidget.saveWidgetData<double>('fraction', m.progress);
      await HomeWidget.saveWidgetData<String>('color', _hex(dayColor(b.fade)));
      // iOS draws Bruno from its own pictures: pose and fade level 0, 3, 6, 9
      await HomeWidget.saveWidgetData<String>('pose', b.pose.name);
      await HomeWidget.saveWidgetData<int>('fade', (b.fade * 10).round());
      final pose = '${b.pose.name}-${(b.fade * 10).round()}';
      if (Platform.isAndroid && pose != _lastPose) {
        await HomeWidget.renderFlutterWidget(
          SizedBox(width: 160, height: 160, child: Center(child: Bruno(pose: b.pose, fade: b.fade, size: 150))),
          key: 'bruno',
          logicalSize: const Size(160, 160),
        );
        _lastPose = pose;
      }
      await HomeWidget.updateWidget(androidName: androidName, iOSName: iosName);
      if (Platform.isIOS) await HomeWidget.updateWidget(iOSName: 'LiveFitnessLockWidget');
      final installed = await HomeWidget.getInstalledWidgets();
      m.setWidgetAdded(installed.isNotEmpty);
    } catch (e) {
      debugPrint('widget: $e');
    }
  }

  /// Android 8+: asks the launcher to add the widget in one tap.
  static Future<bool> requestPin() async {
    if (!Platform.isAndroid) return false;
    try {
      if (await HomeWidget.isRequestPinWidgetSupported() != true) return false;
      await HomeWidget.requestPinWidget(androidName: androidName);
      return true;
    } catch (_) {
      return false;
    }
  }

  static String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
}
