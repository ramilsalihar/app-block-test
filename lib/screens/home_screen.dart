import 'dart:io';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/app_info.dart';
import '../services/app_control_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final TabController _tabController;

  bool _hasUsagePerm = false;
  bool _isServiceRunning = false;
  bool _hasOverlayPerm = false;
  bool _hasNotificationPerm = false;
  List<AppInfo> _installedApps = [];
  List<String> _blockedApps = [];
  Map<String, int> _appLimits = {};
  bool _loading = false;

  bool get _blockingActive => _isServiceRunning;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addObserver(this);
    _checkPermissions();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPermissions();
    }
  }

  Future<void> _checkPermissions() async {
    final hasUsage = await AppControlService.hasUsageStatsPermission();
    final isRunning = Platform.isAndroid
        ? await AppControlService.isBlockServiceRunning()
        : false;
    final hasOverlay = Platform.isAndroid
        ? await Permission.systemAlertWindow.isGranted
        : true;
    final hasNotification = Platform.isAndroid
        ? await Permission.notification.isGranted
        : true;
    final blocked = await AppControlService.getBlockedApps();
    final limits = await AppControlService.getAppLimits();
    if (!mounted) return;
    setState(() {
      _hasUsagePerm = hasUsage;
      _isServiceRunning = isRunning;
      _hasOverlayPerm = hasOverlay;
      _hasNotificationPerm = hasNotification;
      _blockedApps = blocked;
      _appLimits = limits;
    });
    await _syncBlockingService();
  }

  Future<void> _syncBlockingService() async {
    if (!Platform.isAndroid) return;
    final canBlock = _hasUsagePerm && _hasOverlayPerm;
    if (canBlock && !_isServiceRunning) {
      await AppControlService.startBlockService();
      if (mounted) setState(() => _isServiceRunning = true);
    } else if (!canBlock && _isServiceRunning) {
      await AppControlService.stopBlockService();
      if (mounted) setState(() => _isServiceRunning = false);
    }
  }

  Future<void> _requestNotificationPermission() async {
    await Permission.notification.request();
    await _checkPermissions();
  }

  Future<void> _loadInstalledApps() async {
    setState(() => _loading = true);
    try {
      final maps = await AppControlService.getInstalledApps();
      final usageStats = _hasUsagePerm
          ? await AppControlService.getUsageStats()
          : <String, int>{};
      final limits = await AppControlService.getAppLimits();

      final apps = maps.map(AppInfo.fromMap).toList();
      for (final app in apps) {
        app.usageTimeMs = usageStats[app.packageName] ?? 0;
      }
      apps.sort((a, b) => b.usageTimeMs.compareTo(a.usageTimeMs));

      if (!mounted) return;
      setState(() {
        _installedApps = apps;
        _appLimits = limits;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleBlock(String packageName) async {
    final updated = List<String>.from(_blockedApps);
    if (updated.contains(packageName)) {
      updated.remove(packageName);
    } else {
      updated.add(packageName);
    }
    await AppControlService.setBlockedApps(updated);
    if (!mounted) return;
    setState(() => _blockedApps = updated);
  }

  Future<void> _setLimit(String packageName, int limitMs) async {
    await AppControlService.setAppLimit(packageName, limitMs);
    if (!mounted) return;
    setState(() => _appLimits = {..._appLimits, packageName: limitMs});
  }

  Future<void> _removeLimit(String packageName) async {
    await AppControlService.removeAppLimit(packageName);
    if (!mounted) return;
    final updated = Map<String, int>.from(_appLimits)..remove(packageName);
    setState(() => _appLimits = updated);
  }

  Future<void> _showLimitSheet(BuildContext ctx, AppInfo app) async {
    final existingLimitMs = _appLimits[app.packageName];
    int? selectedMs = existingLimitMs;

    // Presets in milliseconds: 10s for testing, then real limits
    const presets = [10000, 900000, 1800000, 3600000, 7200000, 10800000, 14400000, 21600000];

    await showModalBottomSheet<void>(
      context: ctx,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
                24, 24, 24, MediaQuery.of(sheetCtx).viewInsets.bottom + 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: Colors.blue.shade100,
                      child: Text(
                        app.appName.isNotEmpty
                            ? app.appName[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                            color: Colors.blue, fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(app.appName,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 18)),
                          if (app.usageTimeMs > 0)
                            Text(
                              'Used today: ${app.usageFormatted}',
                              style: TextStyle(
                                  color: Colors.grey.shade600, fontSize: 13),
                            ),
                          if (existingLimitMs != null)
                            Text(
                              'Current limit: ${_formatMs(existingLimitMs)}',
                              style: TextStyle(
                                  color: Colors.blue.shade700, fontSize: 13),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Text('Set daily time limit',
                    style:
                        TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: presets.map((ms) {
                    return ChoiceChip(
                      label: Text(_formatMs(ms)),
                      selected: selectedMs == ms,
                      onSelected: (_) =>
                          setSheetState(() => selectedMs = ms),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 24),
                Row(
                  children: [
                    if (existingLimitMs != null)
                      OutlinedButton(
                        onPressed: () async {
                          await _removeLimit(app.packageName);
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                        },
                        style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red),
                        child: const Text('Remove'),
                      ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.pop(sheetCtx),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: selectedMs != null
                          ? () async {
                              await _setLimit(app.packageName, selectedMs!);
                              if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                            }
                          : null,
                      child: const Text('Set Limit'),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _formatMs(int ms) {
    if (ms < 60000) return '${ms ~/ 1000}s';
    final totalMinutes = ms ~/ 60000;
    if (totalMinutes < 60) return '${totalMinutes}m';
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    return m > 0 ? '${h}h ${m}m' : '${h}h';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('App Blocker'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.security), text: 'Permissions'),
            Tab(icon: Icon(Icons.apps), text: 'Apps'),
            Tab(icon: Icon(Icons.block), text: 'Blocked'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _PermissionsTab(
            hasUsagePerm: _hasUsagePerm,
            isServiceRunning: _isServiceRunning,
            hasOverlayPerm: _hasOverlayPerm,
            hasNotificationPerm: _hasNotificationPerm,
            blockingActive: _blockingActive,
            onRefresh: _checkPermissions,
            onRequestNotification: _requestNotificationPermission,
            onToggleService: () async {
              if (_isServiceRunning) {
                await AppControlService.stopBlockService();
              } else {
                await AppControlService.startBlockService();
              }
              await _checkPermissions();
            },
          ),
          _AppsTab(
            apps: _installedApps,
            blockedApps: _blockedApps,
            appLimits: _appLimits,
            loading: _loading,
            hasUsagePerm: _hasUsagePerm,
            onLoad: _loadInstalledApps,
            onToggleBlock: _toggleBlock,
            onSetLimit: _showLimitSheet,
          ),
          _BlockedTab(
            blockedApps: _blockedApps,
            appLimits: _appLimits,
            allApps: _installedApps,
            onUnblock: _toggleBlock,
            onRemoveLimit: _removeLimit,
          ),
        ],
      ),
    );
  }
}

class _PermissionsTab extends StatelessWidget {
  final bool hasUsagePerm;
  final bool isServiceRunning;
  final bool hasOverlayPerm;
  final bool hasNotificationPerm;
  final bool blockingActive;
  final VoidCallback onRefresh;
  final Future<void> Function() onRequestNotification;
  final Future<void> Function() onToggleService;

  const _PermissionsTab({
    required this.hasUsagePerm,
    required this.isServiceRunning,
    required this.hasOverlayPerm,
    required this.hasNotificationPerm,
    required this.blockingActive,
    required this.onRefresh,
    required this.onRequestNotification,
    required this.onToggleService,
  });

  @override
  Widget build(BuildContext context) {
    final prereqsMet = hasUsagePerm && hasOverlayPerm;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (Platform.isAndroid) _BlockingStatusBanner(active: blockingActive),
        if (Platform.isAndroid) const SizedBox(height: 12),
        _PermissionTile(
          title: 'Usage Stats Access',
          subtitle: Platform.isAndroid
              ? 'Read app usage time (Settings > Special App Access)'
              : 'Family Controls auth (iOS 16+)',
          granted: hasUsagePerm,
          onRequest: Platform.isAndroid
              ? AppControlService.openUsageAccessSettings
              : AppControlService.requestFamilyControlsAuth,
        ),
        if (Platform.isAndroid) ...[
          const SizedBox(height: 12),
          _PermissionTile(
            title: 'Display Over Other Apps',
            subtitle: 'Required to show the block screen on top of apps',
            granted: hasOverlayPerm,
            onRequest: () => Permission.systemAlertWindow.request(),
          ),
          const SizedBox(height: 12),
          _PermissionTile(
            title: 'Post Notifications',
            subtitle: 'Shows the ongoing service notification (Android 13+)',
            granted: hasNotificationPerm,
            onRequest: onRequestNotification,
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: Icon(
                isServiceRunning
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                color: isServiceRunning ? Colors.green : Colors.grey,
                size: 32,
              ),
              title: const Text('Block Service'),
              subtitle: Text(
                isServiceRunning
                    ? 'Running — polling foreground app every 500ms'
                    : prereqsMet
                        ? 'Ready to start'
                        : 'Grant Usage Stats and Overlay first',
              ),
              trailing: FilledButton(
                onPressed:
                    prereqsMet || isServiceRunning ? onToggleService : null,
                style: isServiceRunning
                    ? FilledButton.styleFrom(backgroundColor: Colors.red)
                    : null,
                child: Text(isServiceRunning ? 'Stop' : 'Start'),
              ),
            ),
          ),
        ],
        if (Platform.isIOS) ...[
          const SizedBox(height: 12),
          Card(
            color: Colors.amber.shade50,
            child: const Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('iOS Requirements',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  SizedBox(height: 8),
                  Text(
                    '1. Need Apple entitlement: com.apple.developer.family-controls\n'
                    '   Apply at developer.apple.com > Account > Screen Time API\n\n'
                    '2. Without entitlement, auth fails at runtime.\n\n'
                    '3. Apps must be selected via the system picker (cannot enumerate installed apps on iOS).',
                    style: TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: () async {
              final bundleIds = await AppControlService.showActivityPicker();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                    content:
                        Text('Selected ${bundleIds.length} apps to block')),
              );
            },
            icon: const Icon(Icons.app_settings_alt),
            label: const Text('Select Apps to Block (iOS Picker)'),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh),
          label: const Text('Refresh Status'),
        ),
      ],
    );
  }
}

class _BlockingStatusBanner extends StatelessWidget {
  final bool active;

  const _BlockingStatusBanner({required this.active});

  @override
  Widget build(BuildContext context) {
    final color = active ? Colors.green : Colors.red;
    return Card(
      color: color.withValues(alpha: 0.1),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              active ? Icons.verified_user : Icons.gpp_bad,
              color: color,
              size: 32,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    active ? 'Blocking is active' : 'Blocking is currently inactive',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: color,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    active
                        ? 'Block service is running. Blocked apps will be stopped.'
                        : 'Grant Usage Stats and Overlay, then tap Start on the Block Service below.',
                    style: const TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool granted;
  final Future<dynamic> Function() onRequest;

  const _PermissionTile({
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.onRequest,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(
          granted ? Icons.check_circle : Icons.cancel,
          color: granted ? Colors.green : Colors.red,
          size: 32,
        ),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: granted
            ? const Chip(label: Text('Granted'))
            : FilledButton(
                onPressed: onRequest,
                child: const Text('Grant'),
              ),
      ),
    );
  }
}

class _AppsTab extends StatelessWidget {
  final List<AppInfo> apps;
  final List<String> blockedApps;
  final Map<String, int> appLimits;
  final bool loading;
  final bool hasUsagePerm;
  final VoidCallback onLoad;
  final Future<void> Function(String) onToggleBlock;
  final Future<void> Function(BuildContext, AppInfo) onSetLimit;

  const _AppsTab({
    required this.apps,
    required this.blockedApps,
    required this.appLimits,
    required this.loading,
    required this.hasUsagePerm,
    required this.onLoad,
    required this.onToggleBlock,
    required this.onSetLimit,
  });

  String _formatLimit(int limitMs) {
    if (limitMs < 60000) return '${limitMs ~/ 1000}s';
    final totalMinutes = limitMs ~/ 60000;
    if (totalMinutes < 60) return '${totalMinutes}m';
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    return m > 0 ? '${h}h ${m}m' : '${h}h';
  }

  @override
  Widget build(BuildContext context) {
    if (apps.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (!hasUsagePerm)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Grant Usage Stats permission in the Permissions tab first.',
                  textAlign: TextAlign.center,
                ),
              ),
            FilledButton.icon(
              onPressed: loading ? null : onLoad,
              icon: loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: const Text('Load Apps'),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: loading ? null : onLoad,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text('Refresh (${apps.length} apps)'),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              const Icon(Icons.touch_app, size: 14, color: Colors.grey),
              const SizedBox(width: 4),
              Text(
                'Tap an app to set a daily time limit',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: apps.length,
            itemBuilder: (context, i) {
              final app = apps[i];
              final isBlocked = blockedApps.contains(app.packageName);
              final limitMs = appLimits[app.packageName];
              final isLimitExceeded =
                  limitMs != null && app.usageTimeMs >= limitMs;
              final isEffectivelyBlocked = isBlocked || isLimitExceeded;

              return ListTile(
                onTap: () => onSetLimit(context, app),
                leading: CircleAvatar(
                  backgroundColor: isEffectivelyBlocked
                      ? Colors.red.shade100
                      : Colors.blue.shade100,
                  child: Text(
                    app.appName.isNotEmpty
                        ? app.appName[0].toUpperCase()
                        : '?',
                    style: TextStyle(
                      color:
                          isEffectivelyBlocked ? Colors.red : Colors.blue,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(app.appName),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      app.usageTimeMs > 0
                          ? '${app.usageFormatted} today'
                          : app.packageName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                    if (limitMs != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isLimitExceeded ? Icons.timer_off : Icons.timer,
                            size: 12,
                            color: isLimitExceeded
                                ? Colors.red
                                : Colors.blue.shade700,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            isLimitExceeded
                                ? 'Limit ${_formatLimit(limitMs)} reached'
                                : 'Limit: ${_formatLimit(limitMs)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: isLimitExceeded
                                  ? Colors.red
                                  : Colors.blue.shade700,
                              fontWeight: isLimitExceeded
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (limitMs == null)
                      Icon(Icons.timer_outlined,
                          size: 18, color: Colors.grey.shade400),
                    if (limitMs != null)
                      Icon(Icons.timer,
                          size: 18,
                          color: isLimitExceeded
                              ? Colors.red
                              : Colors.blue.shade300),
                    const SizedBox(width: 4),
                    Switch(
                      value: isBlocked,
                      onChanged: (_) => onToggleBlock(app.packageName),
                      activeThumbColor: Colors.red,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BlockedTab extends StatelessWidget {
  final List<String> blockedApps;
  final Map<String, int> appLimits;
  final List<AppInfo> allApps;
  final Future<void> Function(String) onUnblock;
  final Future<void> Function(String) onRemoveLimit;

  const _BlockedTab({
    required this.blockedApps,
    required this.appLimits,
    required this.allApps,
    required this.onUnblock,
    required this.onRemoveLimit,
  });

  String _nameFor(String packageName) {
    return allApps
        .firstWhere(
          (a) => a.packageName == packageName,
          orElse: () => AppInfo(packageName: packageName, appName: packageName),
        )
        .appName;
  }

  String _formatLimit(int limitMs) {
    if (limitMs < 60000) return '${limitMs ~/ 1000}s limit';
    final totalMinutes = limitMs ~/ 60000;
    if (totalMinutes < 60) return '${totalMinutes}m limit';
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    return m > 0 ? '${h}h ${m}m limit' : '${h}h limit';
  }

  @override
  Widget build(BuildContext context) {
    // Combine manually blocked + apps with limits
    final limitedPkgs = appLimits.keys.toSet();
    final allRestricted = {...blockedApps, ...limitedPkgs}.toList();

    if (allRestricted.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle_outline,
                size: 64, color: Colors.green),
            const SizedBox(height: 16),
            const Text('No apps blocked or limited'),
            const SizedBox(height: 8),
            Text(
              'Go to the Apps tab to block apps or set time limits.',
              style:
                  TextStyle(fontSize: 13, color: Colors.grey.shade600),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: allRestricted.length,
      itemBuilder: (context, i) {
        final pkg = allRestricted[i];
        final isManualBlock = blockedApps.contains(pkg);
        final limitMs = appLimits[pkg];

        return Card(
          child: ListTile(
            leading: Icon(
              isManualBlock ? Icons.block : Icons.timer_off,
              color: Colors.red,
            ),
            title: Text(_nameFor(pkg)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(pkg, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12)),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isManualBlock)
                      const _Tag(label: 'Manual block', color: Colors.red),
                    if (limitMs != null) ...[
                      if (isManualBlock) const SizedBox(width: 4),
                      _Tag(
                          label: _formatLimit(limitMs),
                          color: Colors.orange),
                    ],
                  ],
                ),
              ],
            ),
            trailing: PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              onSelected: (action) async {
                if (action == 'unblock') await onUnblock(pkg);
                if (action == 'remove_limit') await onRemoveLimit(pkg);
              },
              itemBuilder: (_) => [
                if (isManualBlock)
                  const PopupMenuItem(
                      value: 'unblock', child: Text('Unblock')),
                if (limitMs != null)
                  const PopupMenuItem(
                      value: 'remove_limit', child: Text('Remove limit')),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final Color color;

  const _Tag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
            fontSize: 10, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}
