# App Permissions Guide

This app uses several special Android permissions, most of which cannot be granted via a standard
runtime dialog. Each requires the user to navigate to Settings manually — or via ADB for
development/testing.

> **Scope:** This document covers the **Android** detection-via-Accessibility architecture
> (Accessibility Service detects the foreground app → overlay shows the block screen, with Usage
> Stats as display-only). For iOS, blocking goes through Apple's Screen Time API
> (FamilyControls authorization + ManagedSettings shielding) and is documented separately.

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

**Detection caveat (timing):**
- Relying solely on `TYPE_WINDOW_STATE_CHANGED` leaves a brief race window where the blocked
  app can flash visible for a few hundred ms before the overlay is drawn. To minimise this,
  keep the overlay-show path lightweight (pre-warm the overlay view, avoid heavy work in the
  event handler) and consider supplementing with a short `UsageStatsManager` poll on resume.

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
- On Android 12+ the permission is auto-revoked if the app is unused for months
  (see **Re-validating permissions on resume** below).

---

## 4. Post Notifications (`POST_NOTIFICATIONS`)

**What it does:** Allows the app to display notifications, including the persistent
foreground-service notification used to keep monitoring alive.

**Why it's needed:** On Android 13 (API 33)+ this is a **runtime** permission. The blocking
engine typically runs a foreground service, which is legally required to show an ongoing
notification. Without the grant, the notification is suppressed and the service is more
likely to be deprioritised or killed by the system.

**How to grant:**

| Method | Steps |
|--------|-------|
| Standard Android (13+) | Standard runtime dialog on first request, or Settings → Apps → App Blocker → Notifications → Allow |
| ADB (dev/testing) | `adb shell pm grant com.example.app_block_test android.permission.POST_NOTIFICATIONS` |

**Notes:**
- Unlike permissions 1–3, this **can** be requested via a standard runtime dialog.
- Only required on Android 13+; older versions grant it implicitly.

---

## 5. Battery Optimisation Exemption (`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`)

**What it does:** Removes the app from Doze / battery-optimisation restrictions so the
foreground service and Accessibility Service are not killed in the background.

**Why it's needed:** On stock Android, an optimised app can have its background work throttled
or its service terminated, which silently stops blocking. This affects all OEMs, not just MIUI.

**How to grant:**

| Method | Steps |
|--------|-------|
| Standard Android | Settings → Apps → App Blocker → Battery → Unrestricted (or "Don't optimise") |
| In-app prompt | Fire the `ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` intent to show the system dialog directly |
| Verify | `PowerManager.isIgnoringBatteryOptimizations(packageName)` |

> See the **MIUI-Specific Notes** section for additional per-OEM autostart and battery
> requirements (Xiaomi, Huawei, Oppo, Samsung), which go beyond this standard flow.

---

## Re-validating permissions on resume

Checking permissions only at launch is **not sufficient**. Any of the special grants can be
revoked silently while the app is in the background:

- Android 12+ auto-revokes `SYSTEM_ALERT_WINDOW` for apps unused for months.
- OEM security apps / battery managers can disable the Accessibility Service.
- The user can toggle any grant off in Settings at any time.

**Required behaviour:**
1. Re-check **all** permissions on every app foreground/resume (lifecycle `onResume`).
2. If any grant was lost, surface a clear "blocking is currently inactive" state.
3. Route the user back through the specific repair flow for the missing grant.

This single pattern accounts for the majority of "the app stopped working" reports.

---

## Permission Flow Summary

```
App launch / resume
    │
    ▼
Check all permissions  ◄────────────── re-run on every onResume
    │
    ├─ Usage Stats ──────────────────────────► Track app time (display only)
    │
    ├─ Notifications (13+) ───────────────────► Foreground-service notification
    │
    ├─ Battery exemption ─────────────────────► Service survives Doze / OEM killers
    │
    ├─ Accessibility Service ────────────────► Detect blocked app in foreground
    │                                               │
    │                                               ▼
    │                                         Overlay Permission ──► Show block screen
    │
    └─ Accessibility + Overlay granted → blocking works
```

## Blocking works WITHOUT Usage Stats

Usage Stats permission is only needed to **display** how long each app was used.
Blocking itself only needs Accessibility Service + Overlay permission.
(Notification and battery-exemption grants are not strictly required for a single blocking
event, but without them the service is far more likely to be killed before it can act.)

---

## Anti-tamper considerations

A consumer app cannot make blocking truly unbreakable (that requires device-owner / enterprise
provisioning). Design the friction model with these limits in mind:

- **Force-stop** kills the Accessibility Service until the app is next opened. There is no
  reliable way to auto-restart from a force-stopped state; the service re-binds on next launch
  and on reboot.
- **Clock changes** can defeat schedule/limit logic — validate against elapsed/monotonic time
  where possible rather than wall-clock alone.
- **Permission revocation** should trigger the resume-validator above and re-assert state.
- **Uninstall** removes all enforcement; this is an accepted limitation for consumer apps.

---

## Google Play Store compliance

> **This is the single biggest risk to shipping.** An Accessibility-based blocker that grants
> and works perfectly on-device can still be rejected or removed if the Play listing isn't
> compliant. Handle this **before** submission, not after.

1. **Permission Declaration Form (mandatory).** Any app targeting Android 12+ that uses the
   `AccessibilityService` API must complete the Play Console Permission Declaration Form and
   receive approval. The declaration must clearly state the blocking/wellbeing purpose.

2. **`isAccessibilityTool` flag.** Setting `isAccessibilityTool="true"` in the service metadata
   exempts the app from the prominent-disclosure requirement — but this flag is **only** for
   tools that genuinely help people with disabilities. Do **not** set it purely to bypass
   disclosure for a focus/wellbeing app; doing so risks rejection.

3. **Rule-based automation only.** Play policy prohibits the Accessibility API from being used
   to autonomously initiate/plan/execute actions, but permits deterministic, human-defined
   rules ("if blocked app opens, show overlay"). A blocker qualifies as rule-based — keep it
   that way and describe it as such.

4. **Advanced Protection Mode / newer Android (2026).** When a user enables Advanced Protection
   Mode (and on newer Android releases generally), the system can block non-accessibility apps
   from the Accessibility API and revoke already-granted access. Plan for this: detect when the
   service is disabled by the system and consider a `UsageStatsManager`-polling fallback for
   detection so the app degrades gracefully instead of silently failing.

5. **Prominent disclosure & privacy policy.** Disclose the data accessed (foreground app names)
   and why, both in-app on first run and in the store listing / privacy policy.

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

> Other aggressive OEMs (Huawei, Oppo/ColorOS, Vivo, Samsung) have equivalent autostart and
> battery-manager screens. See dontkillmyapp.com for current per-OEM steps.