package com.example.app_block_test

import android.annotation.SuppressLint
import android.app.AppOpsManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.os.Process
import android.provider.Settings
import android.app.usage.UsageStatsManager
import android.accessibilityservice.AccessibilityServiceInfo
import android.view.accessibility.AccessibilityManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val channelName = "com.example.app_block_test/app_control"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            channelName
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getInstalledApps" -> getInstalledApps(result)

                "getUsageStats" -> {
                    val days = call.argument<Int>("days") ?: 1
                    getUsageStats(days, result)
                }

                "hasUsageStatsPermission" ->
                    result.success(hasUsageStatsPermission())

                "openUsageAccessSettings" -> {
                    startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                    result.success(null)
                }

                "hasAccessibilityPermission" ->
                    result.success(hasAccessibilityPermission())

                "openAccessibilitySettings" -> {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(null)
                }

                "setBlockedApps" -> {
                    val packages = call.argument<List<String>>("packages")
                        ?: emptyList()
                    setBlockedApps(packages)
                    result.success(null)
                }

                "getBlockedApps" -> result.success(getBlockedApps())

                "hasBatteryExemption" ->
                    result.success(hasBatteryExemption())

                "requestBatteryExemption" -> {
                    requestBatteryExemption()
                    result.success(null)
                }

                "startBlockingService" -> {
                    AppBlockForegroundService.start(this)
                    result.success(null)
                }

                "stopBlockingService" -> {
                    AppBlockForegroundService.stop(this)
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun getInstalledApps(result: MethodChannel.Result) {
        val pm = packageManager
        val apps = pm.getInstalledApplications(PackageManager.GET_META_DATA)
        val userApps = apps.filter { it.flags and ApplicationInfo.FLAG_SYSTEM == 0 }
        val list = userApps.map { app ->
            mapOf(
                "packageName" to app.packageName,
                "appName" to pm.getApplicationLabel(app).toString()
            )
        }
        result.success(list)
    }

    private fun getUsageStats(days: Int, result: MethodChannel.Result) {
        if (!hasUsageStatsPermission()) {
            result.error("NO_PERMISSION", "Usage stats permission not granted", null)
            return
        }
        val usm = getSystemService(Context.USAGE_STATS_SERVICE) as UsageStatsManager
        val endTime = System.currentTimeMillis()
        val startTime = endTime - days * 24L * 60 * 60 * 1000
        val stats = usm.queryUsageStats(
            UsageStatsManager.INTERVAL_DAILY,
            startTime,
            endTime
        )
        val map = stats
            .filter { it.totalTimeInForeground > 0 }
            .associate { it.packageName to it.totalTimeInForeground }
        result.success(map)
    }

    private fun hasUsageStatsPermission(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS,
                Process.myUid(),
                packageName
            )
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun hasAccessibilityPermission(): Boolean {
        val am = getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
        val enabled = am.getEnabledAccessibilityServiceList(
            AccessibilityServiceInfo.FEEDBACK_ALL_MASK
        )
        return enabled.any {
            it.resolveInfo.serviceInfo.packageName == packageName &&
            it.resolveInfo.serviceInfo.name == AppBlockAccessibilityService::class.java.name
        }
    }

    private fun hasBatteryExemption(): Boolean {
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    @SuppressLint("BatteryLife")
    private fun requestBatteryExemption() {
        if (hasBatteryExemption()) return
        val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
            data = Uri.parse("package:$packageName")
        }
        try {
            startActivity(intent)
        } catch (_: Exception) {
            // Fall back to the battery-optimisation list if the direct dialog is unavailable.
            startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        }
    }

    private fun setBlockedApps(packages: List<String>) {
        val prefs = getSharedPreferences("app_block", Context.MODE_PRIVATE)
        prefs.edit().putStringSet("blocked_packages", packages.toSet()).apply()
        sendBroadcast(Intent("com.example.app_block_test.UPDATE_BLOCKED_APPS"))
    }

    private fun getBlockedApps(): List<String> {
        val prefs = getSharedPreferences("app_block", Context.MODE_PRIVATE)
        return prefs.getStringSet("blocked_packages", emptySet())?.toList()
            ?: emptyList()
    }
}
