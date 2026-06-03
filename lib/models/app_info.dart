class AppInfo {
  final String packageName;
  final String appName;
  int usageTimeMs;

  AppInfo({
    required this.packageName,
    required this.appName,
    this.usageTimeMs = 0,
  });

  factory AppInfo.fromMap(Map<String, dynamic> map) {
    return AppInfo(
      packageName: map['packageName'] as String,
      appName: map['appName'] as String,
      usageTimeMs: map['usageTimeMs'] as int? ?? 0,
    );
  }

  String get usageFormatted {
    final minutes = usageTimeMs ~/ 60000;
    if (minutes < 60) return '${minutes}m';
    final hours = minutes ~/ 60;
    final rem = minutes % 60;
    return rem > 0 ? '${hours}h ${rem}m' : '${hours}h';
  }
}
