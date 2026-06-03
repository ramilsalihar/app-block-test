class BlockRule {
  final String packageName;
  final int dailyLimitMs;
  final bool isBlocked;

  const BlockRule({
    required this.packageName,
    required this.dailyLimitMs,
    this.isBlocked = false,
  });

  factory BlockRule.fromJson(Map<String, dynamic> json) {
    return BlockRule(
      packageName: json['packageName'] as String,
      dailyLimitMs: json['dailyLimitMs'] as int,
      isBlocked: json['isBlocked'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'packageName': packageName,
        'dailyLimitMs': dailyLimitMs,
        'isBlocked': isBlocked,
      };
}
