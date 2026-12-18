import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/db/app_database.dart' hide Color, Colors;
import '../../../core/util/format.dart';
import '../../../core/widgets/ui_kit.dart';
import '../data/customer_repository.dart';
import '../data/record_repository.dart';
import 'customer_edit_screen.dart';
import 'record_detail_screen.dart';
import 'record_edit_screen.dart';
import 'vehicle_detail_screen.dart';
import 'vehicle_edit_screen.dart';

/// Shows one customer's contact details, registered motorcycles, and service/purchase history.
class CustomerDetailScreen extends StatefulWidget {
  const CustomerDetailScreen({super.key, required this.customerId});

  final String customerId;

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  void _reload() {
    if (mounted) setState(() {});
  }

  void _copy(String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Copied $label: $value')));
  }

  @override
  Widget build(BuildContext context) {
    final db = context.read<AppDatabase>();
    final customerRepo = CustomerRepository(db);
    final recordRepo = RecordRepository(db);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer'),
        actions: [
          IconButton(
            tooltip: 'Edit customer',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CustomerEditScreen(customerId: widget.customerId),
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
      body: FutureBuilder<({Customer customer, List<CustomerVehicle> vehicles})?>(
        future: customerRepo.getCustomerWithVehicles(widget.customerId),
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
              icon: Icons.person_off_outlined,
              title: 'Customer not found',
              subtitle: 'This customer may have been deleted.',
            );
          }

          final customer = data.customer;
          final vehicles = data.vehicles;

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Contact card
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      customer.name,
                                      style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                  if (customer.tag != null && customer.tag!.trim().isNotEmpty)
                                    StatusPill(label: customer.tag!.trim(), color: theme.colorScheme.primary),
                                ],
                              ),
                              if (customer.phone != null && customer.phone!.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                _ContactRow(
                                  icon: Icons.phone_outlined,
                                  text: customer.phone!,
                                  onTap: () => _copy('phone', customer.phone!),
                                ),
                              ],
                              if (customer.phoneAlt != null && customer.phoneAlt!.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                _ContactRow(
                                  icon: Icons.phone_forwarded_outlined,
                                  text: '${customer.phoneAlt!} (alt)',
                                  onTap: () => _copy('alt phone', customer.phoneAlt!),
                                ),
                              ],
                              if (customer.email != null && customer.email!.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                _ContactRow(
                                  icon: Icons.email_outlined,
                                  text: customer.email!,
                                  onTap: () => _copy('email', customer.email!),
                                ),
                              ],
                              if (customer.address != null && customer.address!.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                _ContactRow(icon: Icons.location_on_outlined, text: customer.address!),
                              ],
                              if (customer.notes != null && customer.notes!.isNotEmpty) ...[
                                const Divider(height: 20),
                                Text(
                                  customer.notes!,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),

                      // Vehicles section header
                      SectionHeader(
                        title: 'Vehicles',
                        count: vehicles.length,
                        trailing: TextButton.icon(
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add Vehicle'),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => VehicleEditScreen(customerId: widget.customerId),
                            ),
                          ).then((_) => _reload()),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (vehicles.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'No motorcycles registered yet. Tap “Add Vehicle” above.',
                          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.separated(
                    itemCount: vehicles.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final vehicle = vehicles[index];
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: theme.colorScheme.secondaryContainer,
                            foregroundColor: theme.colorScheme.onSecondaryContainer,
                            child: const Icon(Icons.two_wheeler),
                          ),
                          title: FutureBuilder<Machine?>(
                            future: _getMachine(db, vehicle.machineId),
                            builder: (context, mSnap) {
                              final m = mSnap.data;
                              final machineName = m != null ? '${m.brand} ${m.model}' : 'Motorcycle';
                              final title = vehicle.nickname != null && vehicle.nickname!.isNotEmpty
                                  ? '${vehicle.nickname} · $machineName'
                                  : machineName;
                              return Text(title, style: const TextStyle(fontWeight: FontWeight.w600));
                            },
                          ),
                          subtitle: Text(
                            [
                              if (vehicle.licensePlate != null && vehicle.licensePlate!.isNotEmpty)
                                vehicle.licensePlate!,
                              if (vehicle.year != null) '${vehicle.year}',
                              if (vehicle.frameNumber != null && vehicle.frameNumber!.isNotEmpty)
                                'Frame: ${vehicle.frameNumber}',
                            ].join(' · ').isEmpty
                                ? 'Tap for details & service history'
                                : [
                                    if (vehicle.licensePlate != null && vehicle.licensePlate!.isNotEmpty)
                                      vehicle.licensePlate!,
                                    if (vehicle.year != null) '${vehicle.year}',
                                    if (vehicle.frameNumber != null && vehicle.frameNumber!.isNotEmpty)
                                      'Frame: ${vehicle.frameNumber}',
                                  ].join(' · '),
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => VehicleDetailScreen(vehicleId: vehicle.id),
                            ),
                          ).then((_) => _reload()),
                        ),
                      );
                    },
                  ),
                ),

              // Records header
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: FutureBuilder<List<MaintenanceRecord>>(
                    future: recordRepo.getRecordsForCustomer(widget.customerId),
                    builder: (context, recSnap) {
                      final records = recSnap.data ?? const [];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SectionHeader(
                            title: 'Service & Purchase History',
                            count: records.length,
                            trailing: TextButton.icon(
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Add Record'),
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => RecordEditScreen(customerId: widget.customerId),
                                ),
                              ).then((_) => _reload()),
                            ),
                          ),
                          if (recSnap.connectionState == ConnectionState.waiting)
                            const Padding(
                              padding: EdgeInsets.all(24),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (records.isEmpty)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  'No service or purchase records yet.',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            )
                          else
                            Column(
                              children: [
                                for (var i = 0; i < records.length; i++) ...[
                                  if (i > 0) const SizedBox(height: 8),
                                  _RecordTile(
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
                          const SizedBox(height: 28),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<Machine?> _getMachine(AppDatabase db, String machineId) async {
    try {
      return (db.select(db.machines)..where((t) => t.id.equals(machineId))).getSingleOrNull();
    } catch (_) {
      return null;
    }
  }
}

class _ContactRow extends StatelessWidget {
  const _ContactRow({required this.icon, required this.text, this.onTap});

  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = Row(
      children: [
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
        if (onTap != null) Icon(Icons.copy, size: 16, color: theme.colorScheme.onSurfaceVariant),
      ],
    );
    if (onTap == null) return row;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: row),
    );
  }
}

class _RecordTile extends StatelessWidget {
  const _RecordTile({required this.record, required this.onTap});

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
