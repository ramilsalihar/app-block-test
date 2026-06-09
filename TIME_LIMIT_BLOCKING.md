# Time-Limit Blocking — How It Works

## Overview

Users set a daily time limit per app (e.g. 30 minutes for Instagram). Once the app has been used
for that amount of time, a full-screen overlay appears and prevents further use. The block lifts
automatically the next day.

---

## Setting a Limit

1. Go to the **Apps** tab.
2. Tap any app row.
3. Choose a preset (10s · 15m · 30m · 1h · 2h · 3h · 4h · 6h) and tap **Set Limit**.

When you tap Set Limit, two values are stored in `SharedPreferences`:

| Key | Value |
|-----|-------|
| `limit_<packageName>` | Duration in milliseconds (e.g. `600000` for 10 min) |
| `limitStart_<packageName>` | Timestamp of when the limit was set (`System.currentTimeMillis()`) |

The running service is notified immediately via a broadcast
(`com.example.app_block_test.UPDATE_BLOCKED_APPS`) and reloads its in-memory limit map.

---

## How the Service Detects Violations

`AppBlockForegroundService` polls every **500ms** using a `Handler.postDelayed` loop.

### Step 1 — Detect the foreground app

```
UsageStatsManager.queryEvents(now - 2000ms, now)
```

Reads the last 2 seconds of events and finds the most recent
`MOVE_TO_FOREGROUND` event. This tells the service which app the user is currently looking at.

### Step 2 — Check manual blocks

If the foreground app is in the manual block list → show overlay immediately, skip the rest.

### Step 3 — Check time limit

If the foreground app has a time limit set:

1. **Determine the measurement window start:**
   ```
   measureFrom = max(startOfDay, limitSetAt)
   ```
   - If the limit was set **today**: measure from when you tapped "Set Limit".
     This means the user always gets the full duration after setting, regardless of
     how much they had already used the app earlier that day.
   - If the limit was set **before today**: measure from midnight (daily reset).

2. **Count actual usage time** using event log:
   ```
   queryEvents(measureFrom, now)
   → iterate MOVE_TO_FOREGROUND / MOVE_TO_BACKGROUND pairs
   → sum up (backgroundTime - foregroundTime) for each session
   → if app is currently open, add (now - lastForegroundTime)
   ```
   This is millisecond-accurate. `queryUsageStats` is avoided for the enforcement check
   because it has ~1-minute granularity and would break short test limits (e.g. 10s).

3. **Compare:**
   ```
   if (usedMs >= limitMs) → show block overlay
   ```

### Step 4 — Show or remove the overlay

- **Block:** A full-screen `WindowManager` overlay is drawn on top of the app.
  Title: "Time Limit Reached". Message: "You've reached today's limit for this app."
  Button: "Go to Home" — dismisses the overlay and returns to the home screen.

- **Unblock:** As soon as the foreground app is neither manually blocked nor limit-exceeded,
  the overlay is removed.

---

## Daily Reset

The measurement window resets automatically at midnight because `getStartOfDay()` returns the
current day's midnight timestamp. On day 2:

```
limitSetAt (yesterday) < startOfDay (today's midnight)
→ measureFrom = startOfDay
→ usage counted from 00:00 today only
→ user gets a fresh full limit
```

No explicit reset job or alarm is needed.

---

## Two Types of Blocking

| Type | How set | Overlay title | Lifts when |
|------|---------|---------------|------------|
| Manual block | Switch in Apps tab | "App Blocked" | User turns switch off |
| Time limit | Limit sheet | "Time Limit Reached" | Next day (midnight reset) or limit removed |

Both types are enforced by the same foreground service. Manual blocks take priority — if an app
is both manually blocked and limit-exceeded, the "App Blocked" overlay shows.

---

## Data Flow Diagram

```
User taps "Set Limit" (Flutter UI)
    │
    ▼
AppControlService.setAppLimit(pkg, limitMs)
    │  MethodChannel
    ▼
MainActivity.setAppLimit()
    ├── SharedPrefs: limit_<pkg> = limitMs
    ├── SharedPrefs: limitStart_<pkg> = now
    └── Broadcast: UPDATE_BLOCKED_APPS
                │
                ▼
AppBlockForegroundService.loadLimits()
    └── appLimits[pkg] = limitMs
    └── appLimitStarts[pkg] = limitSetAt

── every 500ms ──────────────────────────────────────────────────────
checkForeground()
    ├── queryEvents(now-2s, now) → latestForeground
    ├── latestForeground in blockedPackages? → overlay "App Blocked"
    ├── latestForeground has limit?
    │       ├── measureFrom = max(startOfDay, limitSetAt)
    │       ├── computeUsageMs(measureFrom, now)
    │       └── usedMs >= limitMs? → overlay "Time Limit Reached"
    └── no match → remove overlay (if showing)
```

---

## Removing a Limit

Tap the app row → tap **Remove** in the sheet. This deletes both `limit_<pkg>` and
`limitStart_<pkg>` from SharedPreferences and broadcasts the update. The service stops
enforcing the limit within one poll cycle (≤ 500ms).

---

## Known Constraints

- **Usage Stats permission required.** Without `PACKAGE_USAGE_STATS`, `queryEvents` returns
  nothing and the service cannot measure usage time or detect the foreground app.
- **Overlay permission required.** Without `SYSTEM_ALERT_WINDOW`, the block screen cannot
  be drawn. The service runs but silently fails to show the overlay.
- **Clock manipulation.** A user who changes the device clock backward could bypass daily
  limits. Production apps should validate against a trusted time source if this matters.
- **Force-stop.** Killing the app via Settings → Force Stop stops the service.
  It restarts next time the app is opened (`START_STICKY` only restarts after system-initiated
  kills, not force-stops).
