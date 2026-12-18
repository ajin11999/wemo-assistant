import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/db/app_database.dart' hide Color, Colors;
import '../../../core/util/format.dart';
import '../../../core/widgets/ui_kit.dart';
import '../data/record_repository.dart';
import 'record_edit_screen.dart';
import 'record_item_edit_screen.dart';

/// Shows one maintenance/purchase record, its metadata, and its itemized parts & warranties.
class RecordDetailScreen extends StatefulWidget {
  const RecordDetailScreen({super.key, required this.recordId});

  final String recordId;

  @override
  State<RecordDetailScreen> createState() => _RecordDetailScreenState();
}

class _RecordDetailScreenState extends State<RecordDetailScreen> {
  void _reload() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final db = context.read<AppDatabase>();
    final recordRepo = RecordRepository(db);
    final theme = Theme.of(context);

    return FutureBuilder<({
      MaintenanceRecord record,
      Customer? customer,
      CustomerVehicle? vehicle,
      String? vehicleLabel,
      List<MaintenanceItem> items,
    })?>(
      future: recordRepo.getRecordFull(widget.recordId),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Record')),
            body: Center(child: Text('Error: ${snapshot.error}')),
          );
        }
        final data = snapshot.data;
        if (data == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Record')),
            body: const EmptyView(
              icon: Icons.receipt_long_outlined,
              title: 'Record not found',
              subtitle: 'This record may have been deleted.',
            ),
          );
        }

        final record = data.record;
        final customer = data.customer;
        final vehicle = data.vehicle;
        final items = data.items;
        final isService = record.type == 'service';
        final typeColor = isService ? Colors.blue.shade700 : Colors.green.shade700;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Record Details'),
            actions: [
              IconButton(
                tooltip: 'Edit record',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () {
                  if (customer == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Cannot edit record: customer record is missing.')),
                    );
                    return;
                  }
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => RecordEditScreen(
                        recordId: widget.recordId,
                        customerId: customer.id,
                        vehicleId: vehicle?.id,
                      ),
                    ),
                  ).then((value) {
                    if (!mounted) return;
                    if (value == 'deleted') {
                      Navigator.pop(context);
                    } else {
                      _reload();
                    }
                  });
                },
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => RecordItemEditScreen(recordId: widget.recordId)),
            ).then((_) => _reload()),
            icon: const Icon(Icons.add),
            label: const Text('Add Item'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
            children: [
              // Record summary card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          StatusPill(label: isService ? 'Service' : 'Purchase', color: typeColor),
                          const SizedBox(width: 10),
                          Text(
                            formatDateShort(record.date),
                            style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        record.description,
                        style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 12),
                      if (customer != null) _MetaRow(label: 'Customer', value: customer.name),
                      if (customer?.phone != null && customer!.phone!.isNotEmpty)
                        _MetaRow(label: 'Phone', value: customer.phone!),
                      if (data.vehicleLabel != null) _MetaRow(label: 'Vehicle', value: data.vehicleLabel!),
                      if (record.invoiceNumber != null && record.invoiceNumber!.isNotEmpty)
                        _MetaRow(label: 'Invoice', value: record.invoiceNumber!),
                      if (record.totalAmount != null)
                        _MetaRow(label: 'Total', value: formatIdr(record.totalAmount), bold: true),
                      if (record.notes != null && record.notes!.isNotEmpty) ...[
                        const Divider(height: 20),
                        Text(
                          record.notes!,
                          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              SectionHeader(
                title: 'Parts & Items',
                count: items.length,
                trailing: Text(
                  'Tap item to edit',
                  style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),

              if (items.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      'No parts logged yet. Tap “Add Item” below to record replaced/sold parts and warranties.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ),
                )
              else
                Column(
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0) const SizedBox(height: 8),
                      _ItemCard(
                        item: items[i],
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => RecordItemEditScreen(
                              itemId: items[i].id,
                              recordId: items[i].maintenanceRecordId,
                            ),
                          ),
                        ).then((_) => _reload()),
                      ),
                    ],
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.label, required this.value, this.bold = false});
  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: bold ? FontWeight.w700 : FontWeight.w400),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard({required this.item, required this.onTap});
  final MaintenanceItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final warranty = item.hasWarranty && item.warrantyExpiryDate != null
        ? describeWarranty(item.warrantyExpiryDate!)
        : null;
    final wColor = warranty == null
        ? Colors.green.shade700
        : warranty.expired
            ? theme.colorScheme.error
            : warranty.urgent
                ? Colors.orange.shade800
                : warranty.soon
                    ? Colors.blue.shade700
                    : Colors.green.shade700;

    final titleText = [
      formatCategory(item.category),
      if (item.brand != null && item.brand!.isNotEmpty) item.brand!,
    ].join(' · ');

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(titleText, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                  ),
                  if (warranty != null) ...[
                    const SizedBox(width: 8),
                    StatusPill(label: warranty.label, color: wColor),
                  ],
                ],
              ),
              if (item.partNumber != null && item.partNumber!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'Part #: ${item.partNumber}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Text(
                [
                  'Qty ${item.quantity}',
                  if (item.unitPrice != null) formatIdr(item.unitPrice),
                ].join(' · '),
                style: theme.textTheme.bodyMedium,
              ),
              if (item.hasWarranty) ...[
                const SizedBox(height: 6),
                Text(
                  [
                    if (item.warrantyPeriodValue != null)
                      'Warranty: ${item.warrantyPeriodValue} ${item.warrantyPeriodUnit ?? 'months'}'
                    else
                      'Warranty enabled',
                    if (item.warrantyExpiryDate != null) 'until ${formatDateShort(item.warrantyExpiryDate)}',
                  ].join(' · '),
                  style: theme.textTheme.bodySmall?.copyWith(color: wColor, fontWeight: FontWeight.w500),
                ),
                if (item.warrantyNotes != null && item.warrantyNotes!.isNotEmpty)
                  Text(item.warrantyNotes!, style: theme.textTheme.bodySmall),
              ],
              if (item.notes != null && item.notes!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  item.notes!,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
