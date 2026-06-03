package com.example.app_block_test

import android.accessibilityservice.AccessibilityService
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.graphics.Color
import android.graphics.PixelFormat
import android.os.Build
import android.view.Gravity
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

class AppBlockAccessibilityService : AccessibilityService() {

    private var blockedPackages = setOf<String>()
    private var overlayView: LinearLayout? = null
    private var windowManager: WindowManager? = null

    private val updateReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            loadBlockedApps()
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        loadBlockedApps()
        val filter = IntentFilter("com.example.app_block_test.UPDATE_BLOCKED_APPS")
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(updateReceiver, filter, RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(updateReceiver, filter)
        }
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event?.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) return
        val pkg = event.packageName?.toString() ?: return
        if (pkg in blockedPackages) {
            showBlockOverlay(pkg)
        } else {
            removeBlockOverlay()
        }
    }

    private fun loadBlockedApps() {
        val prefs = getSharedPreferences("app_block", Context.MODE_PRIVATE)
        blockedPackages = prefs.getStringSet("blocked_packages", emptySet()) ?: emptySet()
    }

    private fun showBlockOverlay(packageName: String) {
        if (overlayView != null) return

        val wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        windowManager = wm

        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.argb(240, 20, 20, 20))
            setPadding(64, 64, 64, 64)
        }

        TextView(this).apply {
            text = "App Blocked"
            setTextColor(Color.WHITE)
            textSize = 28f
            gravity = Gravity.CENTER
            layout.addView(this)
        }

        TextView(this).apply {
            text = packageName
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
                performGlobalAction(GLOBAL_ACTION_HOME)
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

        wm.addView(layout, params)
        overlayView = layout
    }

    private fun removeBlockOverlay() {
        overlayView?.let {
            windowManager?.removeView(it)
            overlayView = null
        }
    }

    override fun onInterrupt() {
        removeBlockOverlay()
    }

    override fun onDestroy() {
        super.onDestroy()
        removeBlockOverlay()
        try {
            unregisterReceiver(updateReceiver)
        } catch (_: Exception) {}
    }
}
