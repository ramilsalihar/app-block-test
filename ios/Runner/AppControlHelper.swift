import Foundation
import UIKit

// FamilyControls + ManagedSettings require:
// 1. Entitlement: com.apple.developer.family-controls
//    Apply at: developer.apple.com > Account > Screen Time API
// 2. iOS 16+
// 3. Add FamilyControls + ManagedSettings frameworks in Xcode

@available(iOS 16.0, *)
class AppControlHelper {
    static let shared = AppControlHelper()
    private init() {}

    var isAuthorized: Bool {
        // Requires FamilyControls import — guarded so it compiles without entitlement
        // Once entitlement is active, replace with:
        //   return AuthorizationCenter.shared.authorizationStatus == .approved
        return UserDefaults.standard.bool(forKey: "family_controls_authorized")
    }

    // Call this from the MethodChannel handler for "requestFamilyControlsAuth"
    // Requires FamilyControls framework linked in Xcode target
    func requestAuthorization() async -> Bool {
        // Uncomment after adding FamilyControls framework + entitlement:
        //
        // import FamilyControls
        // do {
        //     try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        //     let granted = AuthorizationCenter.shared.authorizationStatus == .approved
        //     UserDefaults.standard.set(granted, forKey: "family_controls_authorized")
        //     return granted
        // } catch {
        //     return false
        // }
        return false
    }

    // Shows the system FamilyActivityPicker and returns selected bundle IDs
    // Must be called on main thread; completion returns bundle IDs of chosen apps
    func presentActivityPicker(
        from viewController: UIViewController,
        completion: @escaping ([String]) -> Void
    ) {
        // Uncomment after adding FamilyControls framework + entitlement:
        //
        // import SwiftUI
        // import FamilyControls
        //
        // var selection = FamilyActivitySelection()
        // let picker = FamilyActivityPicker(selection: .constant(selection))
        // ...present via UIHostingController
        //
        // For now return empty — no picker without the entitlement
        completion([])
    }

    func setBlockedApps(bundleIds: [String]) {
        UserDefaults.standard.set(bundleIds, forKey: "blocked_bundle_ids")
        // Uncomment after entitlement + FamilyControls framework:
        //
        // import ManagedSettings
        // guard isAuthorized else { return }
        // let store = ManagedSettingsStore()
        // — shield.applications requires ApplicationToken (opaque, from FamilyActivitySelection)
        // — store them from the picker selection, not from bundle ID strings directly
    }

    func getBlockedApps() -> [String] {
        return UserDefaults.standard.stringArray(forKey: "blocked_bundle_ids") ?? []
    }
}
