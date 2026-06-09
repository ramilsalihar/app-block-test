class AppLimit {
  final String packageName;
  final int limitMs;

  const AppLimit({required this.packageName, required this.limitMs});

  String get formatted {
    final totalMinutes = limitMs ~/ 60000;
    if (totalMinutes < 60) return '$totalMinutes min';
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    return mins > 0 ? '${hours}h ${mins}m' : '${hours}h';
  }
}
