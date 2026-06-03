# app_block_test

A Flutter app-blocker. On Android it uses an Accessibility Service to detect the foreground
app and an overlay to show a block screen. On iOS it goes through Apple's Screen Time
(FamilyControls / ManagedSettings) APIs.

> For the full permission model and how blocking works, see [`PERMISSIONS.md`](PERMISSIONS.md).

---

## Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) installed and on your `PATH`
  (run `flutter doctor` to confirm your setup is healthy).
- A USB cable for your device.

Get dependencies once after cloning:

```bash
flutter pub get
```

Identifiers used below:

| Platform | Value |
|----------|-------|
| Android `applicationId` | `com.example.app_block_test` |
| iOS bundle identifier | `com.example.appBlockTest` |
| Min iOS version | 13.0 (Screen Time blocking features require **iOS 16+**) |

---

## Install on a real Android device

### 1. Enable Developer Options + USB debugging on the phone
1. Settings → About phone → tap **Build number** 7 times to unlock Developer Options.
2. Settings → System → **Developer options** → enable **USB debugging**.
3. (Xiaomi / MIUI only) also enable **Install via USB** and **USB debugging (Security settings)**.

### 2. Connect and verify the device is seen
```bash
flutter devices
# or
adb devices
```
Accept the "Allow USB debugging?" prompt on the phone if it appears.

### 3. Build and install
Debug build (fastest, for testing):
```bash
flutter run --release   # release is recommended so the OS is less likely to kill the service
# or simply:
flutter run
```

Or build an APK and install it manually:
```bash
flutter build apk --release
flutter install --release
# the APK is also at: build/app/outputs/flutter-apk/app-release.apk
```

### 4. Grant the required permissions
The app's **Permissions** tab walks through each grant. Most are special permissions that
**cannot** be granted from a normal dialog — see [`PERMISSIONS.md`](PERMISSIONS.md) for the
per-OEM steps. For development you can grant them over ADB:

```bash
# Usage stats
adb shell appops set com.example.app_block_test android:get_usage_stats allow

# Display over other apps (overlay)
adb shell appops set com.example.app_block_test SYSTEM_ALERT_WINDOW allow

# Notifications (Android 13+)
adb shell pm grant com.example.app_block_test android.permission.POST_NOTIFICATIONS

# Accessibility service (needed on MIUI where the UI hides sideloaded services)
adb shell settings put secure enabled_accessibility_services \
  com.example.app_block_test/.AppBlockAccessibilityService
adb shell settings put secure accessibility_enabled 1
```

> On MIUI / HyperOS also enable **Autostart** and set Battery to **No restrictions** for the
> app, otherwise the service gets killed in the background.

---

## Install on a real iOS device

Building for a physical iPhone requires a **Mac with Xcode** and an Apple ID.

### 1. Trust the computer
Plug the iPhone into the Mac and tap **Trust** on the device when prompted.

### 2. Set up signing in Xcode
```bash
open ios/Runner.xcworkspace
```
1. Select the **Runner** target → **Signing & Capabilities**.
2. Check **Automatically manage signing** and pick your **Team** (a free personal Apple ID
   works for on-device testing).
3. If the bundle ID `com.example.appBlockTest` is taken, change it to something unique
   (e.g. `com.<yourname>.appBlockTest`).

### 3. Screen Time entitlement (required for actual blocking)
iOS blocking uses Apple's **Family Controls** framework, which needs the
`com.apple.developer.family-controls` entitlement:
1. Request it at [developer.apple.com](https://developer.apple.com) → Account → Screen Time API.
2. Once approved, add the **Family Controls** capability in Xcode and link the
   `FamilyControls` + `ManagedSettings` frameworks.

Without the entitlement the app still installs and runs, but authorization returns `false`
and no apps can be shielded (see [`PERMISSIONS.md`](PERMISSIONS.md) and `ios/Runner/AppControlHelper.swift`).

### 4. Build and run
```bash
flutter devices            # confirm the iPhone is listed
flutter run --release      # or: flutter run
```

### 5. Trust the developer profile on the device
For a free Apple ID, the first launch is blocked. On the iPhone go to
**Settings → General → VPN & Device Management → Developer App** → trust your developer
certificate, then reopen the app.

> Apps signed with a free Apple ID expire after 7 days and must be re-installed. A paid
> Apple Developer account (and an approved Family Controls entitlement) is required to
> distribute the app or keep it installed long-term.

---

## Useful commands

```bash
flutter doctor            # verify your toolchain
flutter devices           # list connected devices
flutter analyze           # static analysis
flutter run               # build + install + hot reload on the selected device
```
