import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/connectivity/connectivity_controller.dart';
import '../../core/settings/app_settings.dart';
import '../../core/util/relative_time.dart';
import '../../core/widgets/ui_kit.dart';
import 'data/sync_api.dart';
import 'sync_controller.dart';

/// Straightforward Sync & Connection screen:
/// 1. Clear Sync action + status card right at the top.
/// 2. Server URL & API key settings with "Test connection" verification.
/// 3. Local offline data counts grouped into Catalog vs CRM.
class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  late final TextEditingController _urlController;
  late final TextEditingController _apiKeyController;
  bool _showApiKey = false;
  bool _testing = false;
  String? _testFeedback;
  bool? _testOk;

  static const _crmKeys = {'customers', 'customerVehicles', 'maintenanceRecords', 'maintenanceItems'};

  @override
  void initState() {
    super.initState();
    final settings = context.read<AppSettings>();
    _urlController = TextEditingController(text: settings.baseUrl);
    _apiKeyController = TextEditingController(text: settings.apiKey);
  }

  @override
  void dispose() {
    _urlController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  Future<void> _saveSettings({bool silent = false}) async {
    final settings = context.read<AppSettings>();
    await settings.setBaseUrl(_urlController.text);
    await settings.setApiKey(_apiKeyController.text);
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    if (!silent) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Connection settings saved')));
    }
  }

  Future<void> _testConnection() async {
    await _saveSettings(silent: true);
    if (!mounted) return;
    setState(() {
      _testing = true;
      _testFeedback = null;
      _testOk = null;
    });
    final settings = context.read<AppSettings>();
    final api = SyncApi(baseUrl: settings.baseUrl, apiKey: settings.apiKey);
    try {
      await api.checkAuth();
      if (!mounted) return;
      context.read<ConnectivityController>().probe();
      setState(() {
        _testOk = true;
        _testFeedback = 'Connected — server URL and API key are valid.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testOk = false;
        _testFeedback = e is SyncApiException ? e.message : '$e';
      });
    } finally {
      api.dispose();
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<SyncController>();
    final online = context.watch<ConnectivityController>().online;
    final theme = Theme.of(context);
    final syncing = controller.status == SyncStatus.syncing;

    final catalogCounts = [
      for (final e in controller.tableCounts.entries)
        if (!_crmKeys.contains(e.key)) e,
    ];
    final crmCounts = [
      for (final e in controller.tableCounts.entries)
        if (_crmKeys.contains(e.key)) e,
    ];
    final totalRows = controller.tableCounts.values.fold<int>(0, (a, b) => a + b);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Sync & Connection'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: StatusPill(
              label: online == true ? 'Online' : online == false ? 'Offline' : 'Checking…',
              color: online == true
                  ? Colors.green.shade700
                  : online == false
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<SyncController>().refreshCounts(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            // 1. Primary Sync Action Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _StatusBanner(controller: controller),
                    if (controller.pendingCrmCount > 0 && !syncing) ...[
                      const SizedBox(height: 10),
                      InfoBanner(
                        icon: Icons.cloud_upload_outlined,
                        color: theme.colorScheme.primary,
                        title:
                            '${controller.pendingCrmCount} local CRM change${controller.pendingCrmCount == 1 ? '' : 's'} ready to upload',
                        subtitle: 'Tap Sync now to upload your customer & service edits.',
                      ),
                    ],
                    const SizedBox(height: 14),
                    FilledButton.icon(
                      onPressed: syncing ? null : () => context.read<SyncController>().syncNow(),
                      icon: syncing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2.5),
                            )
                          : const Icon(Icons.sync),
                      label: Text(syncing ? 'Syncing…' : 'Sync now'),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: syncing ? null : () => context.read<SyncController>().forceFullSync(),
                      icon: const Icon(Icons.restart_alt),
                      label: const Text('Force full sync'),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Force full sync re-downloads the catalog cleanly while preserving and uploading your local CRM edits.',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // 2. Server Connection Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Server Connection', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(
                      'Entered once on this phone. Stored locally — never compiled into the app.',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _urlController,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Backend URL',
                        helperText: 'Emulator dev default: http://10.0.2.2:8787',
                        prefixIcon: Icon(Icons.link),
                      ),
                      onSubmitted: (_) => _saveSettings(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _apiKeyController,
                      obscureText: !_showApiKey,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: 'API Key',
                        helperText: 'Shop key from owner (used for catalog sync, assistant, and CRM)',
                        prefixIcon: const Icon(Icons.key_outlined),
                        suffixIcon: IconButton(
                          icon: Icon(_showApiKey ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                          tooltip: _showApiKey ? 'Hide key' : 'Show key',
                          onPressed: () => setState(() => _showApiKey = !_showApiKey),
                        ),
                      ),
                      onSubmitted: (_) => _saveSettings(),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _testing ? null : _saveSettings,
                            icon: const Icon(Icons.save_outlined, size: 18),
                            label: const Text('Save'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: _testing ? null : _testConnection,
                            icon: _testing
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.wifi_tethering, size: 18),
                            label: const Text('Test'),
                          ),
                        ),
                      ],
                    ),
                    if (_testFeedback != null) ...[
                      const SizedBox(height: 12),
                      InfoBanner(
                        icon: _testOk == true ? Icons.check_circle_outline : Icons.error_outline,
                        color: _testOk == true ? Colors.green.shade700 : theme.colorScheme.error,
                        title: _testOk == true ? 'Connection verified' : 'Connection failed',
                        subtitle: _testFeedback,
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // 3. Offline Replica Summary
            Card(
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                leading: const Icon(Icons.storage_outlined),
                title: const Text('Offline Data on This Phone'),
                subtitle: Text('$totalRows total rows stored locally'),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                children: [
                  if (crmCounts.isNotEmpty) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'CRM',
                        style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary),
                      ),
                    ),
                    for (final e in crmCounts) _CountTile(label: _pretty(e.key), count: e.value),
                    const Divider(),
                  ],
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'CATALOG',
                      style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary),
                    ),
                  ),
                  for (final e in catalogCounts) _CountTile(label: _pretty(e.key), count: e.value),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.controller});
  final SyncController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final (IconData icon, Color color, String title, String subtitle) = switch (controller.status) {
      SyncStatus.idle => (
        Icons.info_outline,
        scheme.onSurfaceVariant,
        controller.lastSyncedAt == null ? 'Not synced yet' : 'Up to date locally',
        controller.lastSyncedAt == null
            ? 'Enter your backend URL & API key below, then tap Sync now.'
            : 'Last synced ${relativeAgo(controller.lastSyncedAt!)}.',
      ),
      SyncStatus.syncing => (
        Icons.sync,
        scheme.primary,
        controller.syncPhase.isEmpty ? 'Syncing…' : controller.syncPhase,
        '${controller.pagesPulled} page(s) · ${controller.rowsPulled} row(s) downloaded',
      ),
      SyncStatus.success => (
        Icons.check_circle_outline,
        Colors.green.shade700,
        'Sync complete',
        [
          if (controller.rowsPushed > 0) 'Uploaded ${controller.rowsPushed} CRM row(s)',
          'Pulled ${controller.rowsPulled} row(s) & ${controller.imagesFetched} image(s)',
          if (controller.lastSyncedAt != null) relativeAgo(controller.lastSyncedAt!),
        ].join(' · '),
      ),
      SyncStatus.error => (
        Icons.error_outline,
        scheme.error,
        'Sync failed',
        controller.errorMessage ?? 'Could not complete sync. Check connection and try again.',
      ),
    };

    return InfoBanner(icon: icon, color: color, title: title, subtitle: subtitle);
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({required this.label, required this.count});
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final empty = count == 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          Text(
            '$count',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: empty ? Theme.of(context).colorScheme.onSurfaceVariant : null,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

String _pretty(String camel) {
  final withSpaces = camel.replaceAllMapped(RegExp(r'([A-Z])'), (m) => ' ${m[1]}');
  return withSpaces.isEmpty ? camel : withSpaces[0].toUpperCase() + withSpaces.substring(1);
}
