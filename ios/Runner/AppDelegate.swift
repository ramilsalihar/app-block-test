import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // FlutterImplicitEngineBridge has no binaryMessenger — get it via a registrar
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AppControlPlugin") {
      setupMethodChannel(binaryMessenger: registrar.messenger())
    }
  }

  private func setupMethodChannel(binaryMessenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.example.app_block_test/app_control",
      binaryMessenger: binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {

    case "getInstalledApps":
      // iOS cannot enumerate installed apps (privacy)
      result([])

    case "hasUsageStatsPermission":
      result(AppControlStore.isAuthorized)

    case "hasAccessibilityPermission":
      result(false)

    case "openUsageAccessSettings":
      result(nil)

    case "openAccessibilitySettings":
      result(nil)

    case "requestFamilyControlsAuth":
      // Requires com.apple.developer.family-controls entitlement from Apple.
      // Without it this returns false. Apply at developer.apple.com > Screen Time API.
      result(false)

    case "showActivityPicker":
      // FamilyActivityPicker requires FamilyControls framework + entitlement.
      // Returns empty until entitlement is active and framework is linked in Xcode.
      result([])

    case "setBlockedApps":
      if let args = call.arguments as? [String: Any],
        let packages = args["packages"] as? [String]
      {
        AppControlStore.setBlockedApps(packages)
        result(nil)
      } else {
        result(FlutterError(code: "INVALID_ARGS", message: "packages required", details: nil))
      }

    case "getBlockedApps":
      result(AppControlStore.getBlockedApps())

    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

// Minimal local store — replaces AppControlHelper until FamilyControls entitlement is active
private enum AppControlStore {
  static var isAuthorized: Bool {
    UserDefaults.standard.bool(forKey: "family_controls_authorized")
  }

  static func setBlockedApps(_ bundleIds: [String]) {
    UserDefaults.standard.set(bundleIds, forKey: "blocked_bundle_ids")
  }

  static func getBlockedApps() -> [String] {
    UserDefaults.standard.stringArray(forKey: "blocked_bundle_ids") ?? []
  }
}
