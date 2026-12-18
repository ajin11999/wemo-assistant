import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/db/app_database.dart' hide Color, Colors;
import '../../../core/util/format.dart';
import '../../../core/widgets/ui_kit.dart';
import '../data/record_item_repository.dart';
import 'record_detail_screen.dart';

/// Offline view of expiring & recently expired part warranties from CRM records.
class WarrantiesScreen extends StatefulWidget {
  const WarrantiesScreen({super.key});

  @override
  State<WarrantiesScreen> createState() => _WarrantiesScreenState();
}

class _WarrantiesScreenState extends State<WarrantiesScreen> {
  int _days = 30;
  int _reloadTick = 0;

  @override
  Widget build(BuildContext context) {
    final db = context.read<AppDatabase>();
    final repo = RecordItemRepository(db);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Warranties')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 7, label: Text('7 days')),
                  ButtonSegment(value: 30, label: Text('30 days')),
                  ButtonSegment(value: 90, label: Text('90 days')),
                ],
                selected: {_days},
                onSelectionChanged: (s) => setState(() => _days = s.first),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<
                List<({MaintenanceItem item, String? customerName, String? customerPhone, String? recordDescription})>>(
              key: ValueKey('$_days-$_reloadTick'),
              future: repo.getWarrantyOverview(days: _days),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final items = snap.data ?? const [];
                if (items.isEmpty) {
                  return EmptyView(
                    icon: Icons.verified_user_outlined,
                    title: 'No warranties due within $_days days',
                    subtitle: 'Parts recorded with warranties will appear here as their expiry date approaches.',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final row = items[i];
                    final item = row.item;
                    final w = item.warrantyExpiryDate != null ? describeWarranty(item.warrantyExpiryDate!) : null;
                    final badgeColor = w == null
                        ? theme.colorScheme.primary
                        : w.expired
                            ? theme.colorScheme.error
                            : w.urgent
                                ? Colors.orange.shade800
                                : w.soon
                                    ? Colors.blue.shade700
                                    : Colors.green.shade700;

                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                row.customerName ?? 'Customer',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (w != null) ...[
                              const SizedBox(width: 8),
                              StatusPill(label: w.label, color: badgeColor),
                            ],
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 2),
                            Text(
                              [
                                formatCategory(item.category),
                                if (item.brand != null && item.brand!.isNotEmpty) item.brand!,
                                if (item.partNumber != null && item.partNumber!.isNotEmpty) item.partNumber!,
                              ].join(' · '),
                            ),
                            if (item.warrantyExpiryDate != null)
                              Text(
                                'Expires ${formatDateShort(item.warrantyExpiryDate)}${row.customerPhone != null ? ' · ${row.customerPhone}' : ''}',
                                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                              ),
                          ],
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => RecordDetailScreen(recordId: item.maintenanceRecordId),
                          ),
                        ).then((_) {
                          if (mounted) setState(() => _reloadTick++);
                        }),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
