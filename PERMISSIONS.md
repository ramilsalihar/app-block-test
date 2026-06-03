# App Permissions Guide

This app uses three special Android permissions that cannot be granted via a standard runtime dialog.
Each requires the user to navigate to Settings manually — or via ADB for development/testing.

---

## 1. Usage Stats Access (`PACKAGE_USAGE_STATS`)

**What it does:** Reads how long each app was used in the foreground (per day/week).

**Why it's needed:** Android doesn't expose app usage time through a normal API. This special
permission gives access to `UsageStatsManager`, which returns foreground usage per package.

**How to grant:**

| Method | Steps |
|--------|-------|
| Standard Android | Settings → Apps → Special App Access → Usage Access → App Blocker → Enable |
| MIUI / Xiaomi | Settings → Additional Settings → Privacy → Special App Access → Usage Access → App Blocker |
| ADB (dev/testing) | `adb shell appops set com.example.app_block_test android:get_usage_stats allow` |

**Notes:**
- This is a **privileged** permission — `requestPermissions()` has no effect.
- The app uses `AppOpsManager` to check if it's granted.
- Without this, usage time shows as 0 for all apps (blocking still works).

---

## 2. Accessibility Service

**What it does:** Receives a system event every time the foreground app changes
(`TYPE_WINDOW_STATE_CHANGED`). The service reads the package name of the new foreground app
and cross-checks it against the blocked list.

**Why it's needed:** Android has no public API to observe the foreground app in real time from
a background process. The `AccessibilityService` is the only approved mechanism for this.

**How it blocks apps:**
1. User opens a blocked app.
2. Android fires `TYPE_WINDOW_STATE_CHANGED` event.
3. `AppBlockAccessibilityService` receives the event and reads `event.packageName`.
4. Package name is in the blocked list → overlay window is shown on top.
5. User taps "Go to Home" → overlay dismissed, user sent to home screen.

**How to grant:**

| Method | Steps |
|--------|-------|
| Standard Android | Settings → Accessibility → Downloaded Apps → App Blocker → Enable → Allow |
| Samsung | Settings → Accessibility → Installed Apps → App Blocker → Enable |
| MIUI / Xiaomi | Settings → Additional Settings → Accessibility → Downloaded Apps → App Blocker |
| ADB (dev/testing) | See commands below |

**ADB commands for testing (MIUI / when UI doesn't show the service):**

```bash
# Enable the accessibility service
adb shell settings put secure enabled_accessibility_services \
  com.example.app_block_test/.AppBlockAccessibilityService

# Enable accessibility globally
adb shell settings put secure accessibility_enabled 1

# Verify
adb shell settings get secure enabled_accessibility_services
```

**Notes:**
- MIUI and other heavily customised Android skins (HyperOS, OneUI, ColorOS) sometimes hide
  third-party accessibility services that were not installed from the Play Store.
- The ADB method bypasses the UI restriction and works on all devices.
- The service persists across reboots once enabled.
- Uninstalling the app automatically removes the service registration.

---

## 3. Display Over Other Apps (`SYSTEM_ALERT_WINDOW`)

**What it does:** Allows the app to draw a full-screen window on top of any other app.

**Why it's needed:** When a blocked app is detected by the Accessibility Service, the blocking
screen must appear **over** the blocked app. Without this permission the overlay cannot be shown.

**How to grant:**

| Method | Steps |
|--------|-------|
| Standard Android | Settings → Apps → Special App Access → Display Over Other Apps → App Blocker → Allow |
| MIUI / Xiaomi | Settings → Apps → Manage Apps → App Blocker → Other Permissions → Display Pop-up Windows |
| ADB (dev/testing) | `adb shell appops set com.example.app_block_test SYSTEM_ALERT_WINDOW allow` |

**Notes:**
- Checked via `Settings.canDrawOverlays(context)` on Android.
- Tapping Grant in the app opens the system settings page directly for this app.
- On Android 12+ the permission is auto-revoked if the app is unused for months.

---

## Permission Flow Summary

```
App launch
    │
    ▼
Check all 3 permissions
    │
    ├─ Usage Stats ──────────────────────────► Track app time
    │
    ├─ Accessibility Service ────────────────► Detect blocked app in foreground
    │                                               │
    │                                               ▼
    │                                         Overlay Permission ──► Show block screen
    │
    └─ All 3 granted → full blocking works
```

## Blocking works WITHOUT Usage Stats

Usage Stats permission is only needed to **display** how long each app was used.
Blocking itself only needs Accessibility Service + Overlay permission.

---

## MIUI-Specific Notes

MIUI (Xiaomi) and HyperOS have additional security layers:

1. **Sideloaded APKs** (installed outside Play Store) are restricted from appearing in the
   Accessibility service list. Use the ADB command above during development.

2. **Battery optimisation** can kill the Accessibility Service. Disable it:
   Settings → Apps → App Blocker → Battery Saver → No restrictions

3. **Auto-start** must be enabled for the service to survive reboot:
   Settings → Apps → App Blocker → Auto-start → Enable

4. **MIUI Security app** may override the accessibility setting. Check:
   Security app → Permissions → Accessibility → App Blocker → Allow
