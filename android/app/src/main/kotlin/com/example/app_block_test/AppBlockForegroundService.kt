package com.example.app_block_test

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

/**
 * Polls UsageStatsManager every 500ms to detect the foreground app.
 * When a blocked app is detected, draws a full-screen overlay.
 * Does NOT require Accessibility Service — only PACKAGE_USAGE_STATS + SYSTEM_ALERT_WINDOW.
 */
class AppBlockForegroundService : Service() {

    companion object {
        private const val CHANNEL_ID = "app_block_channel"
        private const val NOTIFICATION_ID = 1001
        private const val POLL_MS = 500L

        fun start(context: Context) {
            val intent = Intent(context, AppBlockForegroundService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, AppBlockForegroundService::class.java))
        }
    }

    private var blockedPackages = setOf<String>()
    private var appLimits = mapOf<String, Long>()
    private var appLimitStarts = mapOf<String, Long>()
    private var overlayView: LinearLayout? = null
    private var windowManager: WindowManager? = null
    private val handler = Handler(Looper.getMainLooper())
    private var currentOverlayPackage: String? = null

    private val updateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            loadBlockedApps()
            loadLimits()
            // If the overlay is showing and the target is no longer blocked, dismiss it immediately
            currentOverlayPackage?.let { pkg ->
                val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
                if (!isEffectivelyBlocked(usm, pkg, System.currentTimeMillis())) {
                    currentOverlayPackage = null
                    removeBlockOverlay()
                }
            }
        }
    }

    private val pollRunnable = object : Runnable {
        override fun run() {
            checkForeground()
            handler.postDelayed(this, POLL_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        val notification = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(NOTIFICATION_ID, notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
        loadBlockedApps()
        loadLimits()
        registerUpdateReceiver()
        handler.post(pollRunnable)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int) = START_STICKY
    override fun onBind(intent: Intent?): IBinder? = null

    private fun checkForeground() {
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val now = System.currentTimeMillis()

        // Detect latest foreground app from recent events
        val recentEvents = usm.queryEvents(now - 2000L, now)
        var latestForeground: String? = null
        val ev = UsageEvents.Event()
        while (recentEvents.hasNextEvent()) {
            recentEvents.getNextEvent(ev)
            if (ev.eventType == UsageEvents.Event.MOVE_TO_FOREGROUND) {
                latestForeground = ev.packageName
            }
        }

        if (latestForeground == null) {
            // No foreground change detected — if overlay is showing, check if it's still needed
            currentOverlayPackage?.let { pkg ->
                if (!isEffectivelyBlocked(usm, pkg, now)) {
                    currentOverlayPackage = null
                    removeBlockOverlay()
                }
            }
            return
        }

        if (isEffectivelyBlocked(usm, latestForeground, now)) {
            if (currentOverlayPackage != latestForeground) {
                currentOverlayPackage = latestForeground
                val isTimeLimit = latestForeground !in blockedPackages
                showBlockOverlay(latestForeground, isTimeLimitReached = isTimeLimit)
            }
        } else {
            if (currentOverlayPackage != null) {
                currentOverlayPackage = null
                removeBlockOverlay()
            }
        }
    }

    private fun isEffectivelyBlocked(usm: UsageStatsManager, pkg: String, now: Long): Boolean {
        if (pkg in blockedPackages) return true
        val limitMs = appLimits[pkg] ?: return false
        val startOfDay = getStartOfDay()
        val limitSetAt = appLimitStarts[pkg] ?: 0L
        val measureFrom = if (limitSetAt > startOfDay) limitSetAt else startOfDay
        return computeUsageMs(usm, pkg, measureFrom, now) >= limitMs
    }

    private fun computeUsageMs(
        usm: UsageStatsManager,
        packageName: String,
        since: Long,
        now: Long
    ): Long {
        val events = usm.queryEvents(since, now)
        val ev = UsageEvents.Event()
        var totalMs = 0L
        var lastFgTime = -1L
        while (events.hasNextEvent()) {
            events.getNextEvent(ev)
            if (ev.packageName != packageName) continue
            when (ev.eventType) {
                UsageEvents.Event.MOVE_TO_FOREGROUND -> lastFgTime = ev.timeStamp
                UsageEvents.Event.MOVE_TO_BACKGROUND -> {
                    if (lastFgTime >= 0) {
                        totalMs += ev.timeStamp - lastFgTime
                        lastFgTime = -1
                    }
                }
            }
        }
        // App currently in foreground — count current session
        if (lastFgTime >= 0) totalMs += now - lastFgTime
        return totalMs
    }

    private fun getStartOfDay(): Long {
        val cal = java.util.Calendar.getInstance()
        cal.set(java.util.Calendar.HOUR_OF_DAY, 0)
        cal.set(java.util.Calendar.MINUTE, 0)
        cal.set(java.util.Calendar.SECOND, 0)
        cal.set(java.util.Calendar.MILLISECOND, 0)
        return cal.timeInMillis
    }

    private fun loadBlockedApps() {
        val prefs = getSharedPreferences("app_block", Context.MODE_PRIVATE)
        blockedPackages = prefs.getStringSet("blocked_packages", emptySet()) ?: emptySet()
    }

    private fun loadLimits() {
        val prefs = getSharedPreferences("app_block", Context.MODE_PRIVATE)
        fun toLong(value: Any?): Long? = when (value) {
            is Long -> value
            is Int -> value.toLong()
            is Number -> value.toLong()
            else -> null
        }
        appLimits = prefs.all
            .filter { it.key.startsWith("limit_") && !it.key.startsWith("limitStart_") }
            .mapNotNull { (key, value) ->
                toLong(value)?.let { key.removePrefix("limit_") to it }
            }
            .toMap()
        appLimitStarts = prefs.all
            .filter { it.key.startsWith("limitStart_") }
            .mapNotNull { (key, value) ->
                toLong(value)?.let { key.removePrefix("limitStart_") to it }
            }
            .toMap()
    }

    private fun showBlockOverlay(packageName: String, isTimeLimitReached: Boolean = false) {
        if (overlayView != null) return
        if (!Settings.canDrawOverlays(this)) return

        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        windowManager = wm

        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.argb(240, 20, 20, 20))
            setPadding(64, 64, 64, 64)
        }

        TextView(this).apply {
            text = if (isTimeLimitReached) "Time Limit Reached" else "App Blocked"
            setTextColor(Color.WHITE)
            textSize = 28f
            gravity = Gravity.CENTER
            layout.addView(this)
        }

        TextView(this).apply {
            text = if (isTimeLimitReached) "You've reached today's limit for this app." else packageName
            setTextColor(Color.LTGRAY)
            textSize = 14f
            gravity = Gravity.CENTER
            setPadding(0, 16, 0, 48)
            layout.addView(this)
        }

        Button(this).apply {
            text = "Go to Home"
            setOnClickListener {
                removeBlockOverlay()
                startActivity(Intent(Intent.ACTION_MAIN).apply {
                    addCategory(Intent.CATEGORY_HOME)
                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                })
            }
            layout.addView(this)
        }

        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else
            @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            type,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        )

        try {
            wm.addView(layout, params)
            overlayView = layout
        } catch (_: Exception) {}
    }

    private fun removeBlockOverlay() {
        overlayView?.let {
            try { windowManager?.removeView(it) } catch (_: Exception) {}
            overlayView = null
        }
    }

    private fun registerUpdateReceiver() {
        val filter = IntentFilter("com.example.app_block_test.UPDATE_BLOCKED_APPS")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(updateReceiver, filter, RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(updateReceiver, filter)
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID, "App Blocker", NotificationManager.IMPORTANCE_LOW
            ).apply { description = "App blocking is active" }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    private fun buildNotification(): Notification {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
                .setSmallIcon(android.R.drawable.ic_lock_lock)
                .setContentTitle("App Blocker Active")
                .setContentText("Monitoring app usage")
                .setOngoing(true)
                .build()
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
                .setSmallIcon(android.R.drawable.ic_lock_lock)
                .setContentTitle("App Blocker Active")
                .setContentText("Monitoring app usage")
                .setOngoing(true)
                .build()
        }
    }

    override fun onDestroy() {
        super.onDestroy()
        handler.removeCallbacks(pollRunnable)
        removeBlockOverlay()
        try { unregisterReceiver(updateReceiver) } catch (_: Exception) {}
    }
}
