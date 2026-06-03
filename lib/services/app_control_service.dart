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

  static Future<bool> hasAccessibilityPermission() async {
    return await _channel.invokeMethod<bool>('hasAccessibilityPermission') ??
        false;
  }

  static Future<void> openAccessibilitySettings() async {
    await _channel.invokeMethod('openAccessibilitySettings');
  }

  static Future<void> setBlockedApps(List<String> packageNames) async {
    await _channel.invokeMethod('setBlockedApps', {'packages': packageNames});
  }

  static Future<List<String>> getBlockedApps() async {
    final result = await _channel.invokeMethod<List>('getBlockedApps');
    return result?.cast<String>() ?? [];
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
}
