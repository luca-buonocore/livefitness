import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';

import '../art/bruno.dart';
import '../core/economy.dart';
import '../state/app_model.dart';

/// Sends the day to the home screen widget (Android) and to the home and
/// lock screen widgets (iOS, through the shared app group).
class WidgetSync {
  /// The container shared with the iOS widget. SideStore and AltStore
  /// rename it when they sign the app: the app asks iOS for the real name.
  static String appGroup = 'group.com.live.livefitness';
  static bool _groupResolved = false;

  static Future<String> resolveGroup() async {
    if (_groupResolved || !Platform.isIOS) return appGroup;
    try {
      final g = await const MethodChannel('livefitness/app_group').invokeMethod<String>('id');
      if (g != null && g.isNotEmpty) appGroup = g;
    } catch (e) {
      debugPrint('app group: $e');
    }
    _groupResolved = true;
    return appGroup;
  }
  static const androidName = 'LiveFitnessWidgetProvider';
  static const iosName = 'LiveFitnessWidget';

  static String _lastPose = '';

  static Future<void> update(AppModel m) async {
    if (!(Platform.isAndroid || Platform.isIOS)) return;
    try {
      if (Platform.isIOS) await HomeWidget.setAppGroupId(await resolveGroup());
      final b = m.bruno;
      final progress = m.todayCounted
          ? 'Giornata fatta'
          : m.gymMin > 0 && m.gymMin * stepsGoal ~/ gymGoalMin > m.steps
              ? '${m.gymMin} di $gymGoalMin min in palestra'
              : '${fmtInt(m.steps)} di ${fmtInt(stepsGoal)} passi';
      await HomeWidget.saveWidgetData<int>('days', m.totalDays);
      await HomeWidget.saveWidgetData<int>('streak', m.streak);
      // the iOS widget also reads the steps itself and compares
      await HomeWidget.saveWidgetData<int>('steps', m.steps);
      await HomeWidget.saveWidgetData<String>('label', m.totalDays == 1 ? 'giorno di allenamento' : 'giorni di allenamento');
      await HomeWidget.saveWidgetData<String>('line', b.line);
      await HomeWidget.saveWidgetData<String>('progress', progress);
      await HomeWidget.saveWidgetData<int>('missing', m.todayCounted ? 0 : m.stepsMissing);
      await HomeWidget.saveWidgetData<double>('fraction', m.progress);
      await HomeWidget.saveWidgetData<String>('color', _hex(dayColor(b.fade)));
      // iOS draws Bruno from its own pictures: pose and fade level 0, 3, 6, 9
      await HomeWidget.saveWidgetData<String>('pose', b.pose.name);
      await HomeWidget.saveWidgetData<int>('fade', (b.fade * 10).round());
      // enough for the iOS widget to move on by itself at 16, 20 and midnight
      await HomeWidget.saveWidgetData<String>('mood', b.mood.name);
      await HomeWidget.saveWidgetData<String>('stateDay', m.todayKey);
      await HomeWidget.saveWidgetData<bool>('done', m.todayCounted);
      await HomeWidget.saveWidgetData<int>('idle', m.idle);
      await HomeWidget.saveWidgetData<String>('line_promemoria', m.lineFor(Mood.promemoria));
      await HomeWidget.saveWidgetData<String>('line_carica', m.lineFor(Mood.carica, ahead: 1));
      await HomeWidget.saveWidgetData<String>('line_ieri', m.lineFor(Mood.ieri, ahead: 1, idleDays: 1));
      await HomeWidget.saveWidgetData<String>('line_dramma', m.lineFor(Mood.dramma, ahead: 2, idleDays: 2));
      // the large widget: three activities and the last 14 days
      await HomeWidget.saveWidgetData<String>('stepsText', '${fmtInt(m.steps)} di ${fmtInt(stepsGoal)}');
      await HomeWidget.saveWidgetData<double>('stepsFrac', m.steps / stepsGoal);
      await HomeWidget.saveWidgetData<String>('gymText', '${m.gymMin} di $gymGoalMin min');
      await HomeWidget.saveWidgetData<double>('gymFrac', m.gymMin / gymGoalMin);
      await HomeWidget.saveWidgetData<String>('bikeText', '${m.bikeMin} di $bikeGoalMin min');
      await HomeWidget.saveWidgetData<double>('bikeFrac', m.bikeMin / bikeGoalMin);
      await HomeWidget.saveWidgetData<String>('cal', _calendar(m));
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

  /// Last 14 days, oldest first: o done, i frozen, x stopped, - before the
  /// start, t today still open.
  static String _calendar(AppModel m) {
    final h = m.history.length > 13 ? m.history.sublist(m.history.length - 13) : m.history;
    final past = h.map((e) => e == 'on' ? 'o' : e == 'ice' ? 'i' : 'x').join();
    return '${'-' * (13 - past.length)}$past${m.todayCounted ? 'o' : 't'}';
  }

  static String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
}
