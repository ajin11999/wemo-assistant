import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/db/app_database.dart' hide Color, Colors;
import '../../../core/util/format.dart';
import '../../../core/widgets/ui_kit.dart';
import '../data/record_repository.dart';
import '../data/vehicle_repository.dart';
import 'record_detail_screen.dart';
import 'record_edit_screen.dart';
import 'vehicle_edit_screen.dart';

/// Shows one customer vehicle's details and its maintenance/purchase records.
class VehicleDetailScreen extends StatefulWidget {
  const VehicleDetailScreen({super.key, required this.vehicleId});

  final String vehicleId;

  @override
  State<VehicleDetailScreen> createState() => _VehicleDetailScreenState();
}

class _VehicleDetailScreenState extends State<VehicleDetailScreen> {
  void _reload() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final db = context.read<AppDatabase>();
    final vehicleRepo = VehicleRepository(db);
    final recordRepo = RecordRepository(db);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Vehicle'),
        actions: [
          IconButton(
            tooltip: 'Edit vehicle',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => VehicleEditScreen(vehicleId: widget.vehicleId),
              ),
            ).then((value) {
              if (!mounted) return;
              if (value == 'deleted') {
                Navigator.pop(context);
              } else {
                _reload();
              }
            }),
          ),
        ],
      ),
      body: FutureBuilder<({CustomerVehicle vehicle, Customer? customer, Machine? machine, String? colorLabel})?>(
        future: vehicleRepo.getVehicleWithDetails(widget.vehicleId),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          final data = snapshot.data;
          if (data == null) {
            return const EmptyView(
              icon: Icons.two_wheeler_outlined,
              title: 'Vehicle not found',
              subtitle: 'This vehicle may have been deleted.',
            );
          }

          final vehicle = data.vehicle;
          final customer = data.customer;
          final machine = data.machine;
          final headline = vehicle.nickname != null && vehicle.nickname!.isNotEmpty
              ? vehicle.nickname!
              : machine != null
                  ? '${machine.brand} ${machine.model}'
                  : vehicle.licensePlate ?? 'Vehicle';

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(headline, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                      if (machine != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          [
                            '${machine.brand} ${machine.model}',
                            if (machine.typeCode != null) machine.typeCode!,
                          ].join(' · '),
                          style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (vehicle.licensePlate != null && vehicle.licensePlate!.isNotEmpty)
                        _DetailLine(label: 'License Plate', value: vehicle.licensePlate!),
                      if (vehicle.year != null) _DetailLine(label: 'Year', value: '${vehicle.year}'),
                      if (vehicle.frameNumber != null && vehicle.frameNumber!.isNotEmpty)
                        _DetailLine(label: 'Frame / Serial', value: vehicle.frameNumber!),
                      if (data.colorLabel != null) _DetailLine(label: 'Color', value: data.colorLabel!),
                      if (customer != null) ...[
                        const Divider(height: 20),
                        _DetailLine(label: 'Owner', value: customer.name),
                        if (customer.phone != null && customer.phone!.isNotEmpty)
                          _DetailLine(label: 'Phone', value: customer.phone!),
                      ],
                      if (vehicle.notes != null && vehicle.notes!.isNotEmpty) ...[
                        const Divider(height: 20),
                        Text(
                          vehicle.notes!,
                          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              FutureBuilder<List<MaintenanceRecord>>(
                future: recordRepo.getRecordsForVehicle(widget.vehicleId),
                builder: (context, recordsSnapshot) {
                  final records = recordsSnapshot.data ?? const [];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionHeader(
                        title: 'Maintenance Records',
                        count: records.length,
                        trailing: TextButton.icon(
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add Record'),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RecordEditScreen(
                                customerId: vehicle.customerId,
                                vehicleId: widget.vehicleId,
                              ),
                            ),
                          ).then((_) => _reload()),
                        ),
                      ),
                      if (recordsSnapshot.connectionState == ConnectionState.waiting)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (records.isEmpty)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              'No maintenance records for this vehicle yet.',
                              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            ),
                          ),
                        )
                      else
                        Column(
                          children: [
                            for (var i = 0; i < records.length; i++) ...[
                              if (i > 0) const SizedBox(height: 8),
                              _VehicleRecordCard(
                                record: records[i],
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => RecordDetailScreen(recordId: records[i].id),
                                  ),
                                ).then((_) => _reload()),
                              ),
                            ],
                          ],
                        ),
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _VehicleRecordCard extends StatelessWidget {
  const _VehicleRecordCard({required this.record, required this.onTap});
  final MaintenanceRecord record;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isService = record.type == 'service';
    final color = isService ? Colors.blue.shade700 : Colors.green.shade700;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.14),
          foregroundColor: color,
          child: Icon(isService ? Icons.build_outlined : Icons.shopping_bag_outlined, size: 20),
        ),
        title: Text(record.description, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          [
            isService ? 'Service' : 'Purchase',
            formatDateShort(record.date),
            if (record.totalAmount != null) formatIdr(record.totalAmount),
            if (record.invoiceNumber != null && record.invoiceNumber!.isNotEmpty) '#${record.invoiceNumber}',
          ].join(' · '),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
