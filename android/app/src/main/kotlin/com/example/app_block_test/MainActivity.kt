package com.example.app_block_test

import android.app.AppOpsManager
import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.os.Build
import android.os.Process
import android.provider.Settings
import android.app.usage.UsageStatsManager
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

                "isBlockServiceRunning" ->
                    result.success(isBlockServiceRunning())

                "startBlockService" -> {
                    AppBlockForegroundService.start(this)
                    result.success(null)
                }

                "stopBlockService" -> {
                    AppBlockForegroundService.stop(this)
                    result.success(null)
                }

                "setBlockedApps" -> {
                    val packages = call.argument<List<String>>("packages") ?: emptyList()
                    setBlockedApps(packages)
                    result.success(null)
                }

                "getBlockedApps" -> result.success(getBlockedApps())

                "setAppLimit" -> {
                    val pkg = call.argument<String>("packageName")
                    val limitMs = call.argument<Number>("limitMs")?.toLong()
                    if (pkg == null || limitMs == null) {
                        result.error("MISSING_ARG", "packageName and limitMs required", null)
                    } else {
                        setAppLimit(pkg, limitMs)
                        result.success(null)
                    }
                }

                "removeAppLimit" -> {
                    val pkg = call.argument<String>("packageName")
                    if (pkg == null) {
                        result.error("MISSING_ARG", "packageName required", null)
                    } else {
                        removeAppLimit(pkg)
                        result.success(null)
                    }
                }

                "getAppLimits" -> result.success(getAppLimits())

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
        val stats = usm.queryUsageStats(UsageStatsManager.INTERVAL_DAILY, startTime, endTime)
        val map = stats
            .filter { it.totalTimeInForeground > 0 }
            .associate { it.packageName to it.totalTimeInForeground }
        result.success(map)
    }

    private fun hasUsageStatsPermission(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName
            )
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    @Suppress("DEPRECATION")
    private fun isBlockServiceRunning(): Boolean {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return am.getRunningServices(Int.MAX_VALUE).any {
            it.service.className == AppBlockForegroundService::class.java.name
        }
    }

    private fun setBlockedApps(packages: List<String>) {
        val prefs = getSharedPreferences("app_block", Context.MODE_PRIVATE)
        prefs.edit().putStringSet("blocked_packages", packages.toSet()).apply()
        sendBroadcast(Intent("com.example.app_block_test.UPDATE_BLOCKED_APPS"))
    }

    private fun getBlockedApps(): List<String> {
        val prefs = getSharedPreferences("app_block", Context.MODE_PRIVATE)
        return prefs.getStringSet("blocked_packages", emptySet())?.toList() ?: emptyList()
    }

    private fun setAppLimit(packageName: String, limitMs: Long) {
        val prefs = getSharedPreferences("app_block", Context.MODE_PRIVATE)
        prefs.edit()
            .putLong("limit_$packageName", limitMs)
            .putLong("limitStart_$packageName", System.currentTimeMillis())
            .apply()
        sendBroadcast(Intent("com.example.app_block_test.UPDATE_BLOCKED_APPS"))
    }

    private fun removeAppLimit(packageName: String) {
        val prefs = getSharedPreferences("app_block", Context.MODE_PRIVATE)
        prefs.edit()
            .remove("limit_$packageName")
            .remove("limitStart_$packageName")
            .apply()
        sendBroadcast(Intent("com.example.app_block_test.UPDATE_BLOCKED_APPS"))
    }

    private fun getAppLimits(): Map<String, Long> {
        val prefs = getSharedPreferences("app_block", Context.MODE_PRIVATE)
        return prefs.all
            .filter { it.key.startsWith("limit_") }
            .mapNotNull { (key, value) ->
                val longVal: Long? = when (value) {
                    is Long -> value
                    is Int -> value.toLong()
                    is Number -> value.toLong()
                    else -> null
                }
                longVal?.let { key.removePrefix("limit_") to it }
            }
            .toMap()
    }
}
