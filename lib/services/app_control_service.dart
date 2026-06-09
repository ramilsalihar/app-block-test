import 'package:flutter/services.dart';

class AppControlService {
  static const _channel =
      MethodChannel('com.example.app_block_test/app_control');

  static Future<List<Map<String, dynamic>>> getInstalledApps() async {
    final result = await _channel.invokeMethod<List>('getInstalledApps');
    return result
            ?.map((e) => Map<String, dynamic>.from(e as Map))
            .toList() ??
        [];
  }

  static Future<Map<String, int>> getUsageStats({int days = 1}) async {
    final result =
        await _channel.invokeMethod<Map>('getUsageStats', {'days': days});
    return result?.map((k, v) => MapEntry(k as String, v as int)) ?? {};
  }

  static Future<bool> hasUsageStatsPermission() async {
    return await _channel.invokeMethod<bool>('hasUsageStatsPermission') ??
        false;
  }

  static Future<void> openUsageAccessSettings() async {
    await _channel.invokeMethod('openUsageAccessSettings');
  }

  static Future<bool> isBlockServiceRunning() async {
    return await _channel.invokeMethod<bool>('isBlockServiceRunning') ?? false;
  }

  static Future<void> startBlockService() async {
    await _channel.invokeMethod('startBlockService');
  }

  static Future<void> stopBlockService() async {
    await _channel.invokeMethod('stopBlockService');
  }

  static Future<void> setBlockedApps(List<String> packageNames) async {
    await _channel.invokeMethod('setBlockedApps', {'packages': packageNames});
  }

  static Future<List<String>> getBlockedApps() async {
    final result = await _channel.invokeMethod<List>('getBlockedApps');
    return result?.cast<String>() ?? [];
  }

  // Android only — battery optimisation exemption (PowerManager.isIgnoringBatteryOptimizations)
  static Future<bool> hasBatteryExemption() async {
    return await _channel.invokeMethod<bool>('hasBatteryExemption') ?? false;
  }

  // Android only — fires ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS system dialog
  static Future<void> requestBatteryExemption() async {
    await _channel.invokeMethod('requestBatteryExemption');
  }

  // Android only — starts/stops the foreground service that keeps monitoring alive
  static Future<void> startBlockingService() async {
    await _channel.invokeMethod('startBlockingService');
  }

  static Future<void> stopBlockingService() async {
    await _channel.invokeMethod('stopBlockingService');
  }

  // iOS only — shows FamilyActivityPicker
  static Future<bool> requestFamilyControlsAuth() async {
    return await _channel.invokeMethod<bool>('requestFamilyControlsAuth') ??
        false;
  }

  // iOS only — presents native app picker
  static Future<List<String>> showActivityPicker() async {
    final result = await _channel.invokeMethod<List>('showActivityPicker');
    return result?.cast<String>() ?? [];
  }

  static Future<void> setAppLimit(String packageName, int limitMs) async {
    await _channel.invokeMethod('setAppLimit', {
      'packageName': packageName,
      'limitMs': limitMs,
    });
  }

  static Future<void> removeAppLimit(String packageName) async {
    await _channel.invokeMethod('removeAppLimit', {'packageName': packageName});
  }

  static Future<Map<String, int>> getAppLimits() async {
    final result = await _channel.invokeMethod<Map>('getAppLimits');
    return result?.map((k, v) => MapEntry(k as String, (v as num).toInt())) ?? {};
  }
}
