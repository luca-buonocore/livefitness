import CoreMotion
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  let pedometer = CMPedometer()
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // notifications also while the app is open
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // the name of the container shared with the widget: SideStore and
    // AltStore rename it and write the new name in ALTAppGroups
    if let r = engineBridge.pluginRegistry.registrar(forPlugin: "LiveFitnessAppGroup") {
      FlutterMethodChannel(name: "livefitness/app_group", binaryMessenger: r.messenger())
        .setMethodCallHandler { _, result in
          let base = "group.com.live.livefitness"
          let groups = Bundle.main.object(forInfoDictionaryKey: "ALTAppGroups") as? [String]
          result(groups?.first { $0.hasPrefix(base) } ?? base)
        }
      // today's steps from midnight, as the widget reads them
      FlutterMethodChannel(name: "livefitness/steps", binaryMessenger: r.messenger())
        .setMethodCallHandler { [weak self] _, result in
          guard CMPedometer.isStepCountingAvailable() else { return result(nil) }
          let now = Date()
          self?.pedometer.queryPedometerData(from: Calendar.current.startOfDay(for: now), to: now) { data, _ in
            DispatchQueue.main.async { result(data?.numberOfSteps.intValue) }
          }
        }
    }
  }
}
