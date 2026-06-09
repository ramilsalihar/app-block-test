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
  bool _loading = false;

  // Blocking is active when service is running (it needs usage + overlay internally).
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
    // Special grants can be revoked silently while backgrounded — re-validate on every resume.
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
    if (!mounted) return;
    setState(() {
      _hasUsagePerm = hasUsage;
      _isServiceRunning = isRunning;
      _hasOverlayPerm = hasOverlay;
      _hasNotificationPerm = hasNotification;
      _blockedApps = blocked;
    });
    await _syncBlockingService();
  }

  // Auto-start service when both prerequisites are met; stop when they're revoked.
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

      final apps = maps.map(AppInfo.fromMap).toList();
      for (final app in apps) {
        app.usageTimeMs = usageStats[app.packageName] ?? 0;
      }
      apps.sort((a, b) => b.usageTimeMs.compareTo(a.usageTimeMs));

      if (!mounted) return;
      setState(() => _installedApps = apps);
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
            loading: _loading,
            hasUsagePerm: _hasUsagePerm,
            onLoad: _loadInstalledApps,
            onToggleBlock: _toggleBlock,
          ),
          _BlockedTab(
            blockedApps: _blockedApps,
            allApps: _installedApps,
            onUnblock: _toggleBlock,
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
          // Service control — replaces Accessibility Service
          Card(
            child: ListTile(
              leading: Icon(
                isServiceRunning ? Icons.check_circle : Icons.radio_button_unchecked,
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
                onPressed: prereqsMet || isServiceRunning ? onToggleService : null,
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
                    content: Text('Selected ${bundleIds.length} apps to block')),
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
  final bool loading;
  final bool hasUsagePerm;
  final VoidCallback onLoad;
  final Future<void> Function(String) onToggleBlock;

  const _AppsTab({
    required this.apps,
    required this.blockedApps,
    required this.loading,
    required this.hasUsagePerm,
    required this.onLoad,
    required this.onToggleBlock,
  });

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
          padding: const EdgeInsets.all(8),
          child: FilledButton.icon(
            onPressed: loading ? null : onLoad,
            icon: const Icon(Icons.refresh, size: 18),
            label: Text('Refresh (${apps.length} apps)'),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: apps.length,
            itemBuilder: (context, i) {
              final app = apps[i];
              final isBlocked = blockedApps.contains(app.packageName);
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor:
                      isBlocked ? Colors.red.shade100 : Colors.blue.shade100,
                  child: Text(
                    app.appName.isNotEmpty
                        ? app.appName[0].toUpperCase()
                        : '?',
                    style: TextStyle(
                      color: isBlocked ? Colors.red : Colors.blue,
                    ),
                  ),
                ),
                title: Text(app.appName),
                subtitle: Text(
                  app.usageTimeMs > 0
                      ? '${app.usageFormatted} today · ${app.packageName}'
                      : app.packageName,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Switch(
                  value: isBlocked,
                  onChanged: (_) => onToggleBlock(app.packageName),
                  activeThumbColor: Colors.red,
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
  final List<AppInfo> allApps;
  final Future<void> Function(String) onUnblock;

  const _BlockedTab({
    required this.blockedApps,
    required this.allApps,
    required this.onUnblock,
  });

  String _nameFor(String packageName) {
    return allApps
        .firstWhere(
          (a) => a.packageName == packageName,
          orElse: () =>
              AppInfo(packageName: packageName, appName: packageName),
        )
        .appName;
  }

  @override
  Widget build(BuildContext context) {
    if (blockedApps.isEmpty) {
      return const Center(child: Text('No apps blocked'));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: blockedApps.length,
      itemBuilder: (context, i) {
        final pkg = blockedApps[i];
        return Card(
          child: ListTile(
            leading: const Icon(Icons.block, color: Colors.red),
            title: Text(_nameFor(pkg)),
            subtitle: Text(pkg, overflow: TextOverflow.ellipsis),
            trailing: IconButton(
              icon: const Icon(Icons.lock_open, color: Colors.green),
              onPressed: () => onUnblock(pkg),
              tooltip: 'Unblock',
            ),
          ),
        );
      },
    );
  }
}
