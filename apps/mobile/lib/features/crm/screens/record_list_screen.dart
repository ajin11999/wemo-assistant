import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/db/app_database.dart' hide Color, Colors;
import '../../../core/util/format.dart';
import '../../../core/widgets/ui_kit.dart';
import '../data/customer_repository.dart';
import '../data/record_repository.dart';
import 'customer_search_screen.dart';
import 'record_detail_screen.dart';
import 'record_edit_screen.dart';

/// Lists maintenance & purchase records with type filter + search, reachable both
/// globally from the CRM tab and scoped to a single customer or vehicle.
class RecordListScreen extends StatefulWidget {
  const RecordListScreen({super.key, this.customerId, this.vehicleId});

  final String? customerId;
  final String? vehicleId;

  @override
  State<RecordListScreen> createState() => _RecordListScreenState();
}

class _RecordListScreenState extends State<RecordListScreen> {
  String _filterType = 'all';
  String _query = '';
  final _searchController = TextEditingController();
  List<MaintenanceRecord> _records = const [];
  Map<String, String> _customerNames = const {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadRecords();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadRecords() async {
    final db = context.read<AppDatabase>();
    final repo = RecordRepository(db);
    final custRepo = CustomerRepository(db);

    try {
      final List<MaintenanceRecord> records;
      if (widget.customerId != null) {
        records = await repo.getRecordsForCustomer(widget.customerId!);
      } else if (widget.vehicleId != null) {
        records = await repo.getRecordsForVehicle(widget.vehicleId!);
      } else {
        records = await repo.getAllRecords();
      }
      final customers = await custRepo.getAllCustomers();
      if (!mounted) return;
      setState(() {
        _records = records;
        _customerNames = {for (final c in customers) c.id: c.name};
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error loading records: $e')));
    }
  }

  Future<void> _createRecord() async {
    String? customerId = widget.customerId;
    if (customerId == null) {
      customerId = await Navigator.push<String?>(
        context,
        MaterialPageRoute(builder: (_) => const CustomerSearchScreen()),
      );
    }
    if (customerId == null || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RecordEditScreen(customerId: customerId!, vehicleId: widget.vehicleId),
      ),
    );
    if (mounted) _loadRecords();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = _records.where((r) {
      if (_filterType != 'all' && r.type != _filterType) return false;
      if (q.isEmpty) return true;
      final cname = _customerNames[r.customerId] ?? '';
      final hay = '$cname ${r.description} ${r.invoiceNumber ?? ''} ${r.type}'.toLowerCase();
      return q.split(RegExp(r'\s+')).every(hay.contains);
    }).toList();

    final title = widget.customerId != null
        ? 'Customer Records'
        : widget.vehicleId != null
            ? 'Vehicle Records'
            : 'All Records';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createRecord,
        icon: const Icon(Icons.add),
        label: const Text('New Record'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search by customer, description, or invoice…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'all', label: Text('All')),
                  ButtonSegment(value: 'service', label: Text('Service')),
                  ButtonSegment(value: 'purchase', label: Text('Purchase')),
                ],
                selected: {_filterType},
                onSelectionChanged: (s) => setState(() => _filterType = s.first),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? EmptyView(
                        icon: Icons.receipt_long_outlined,
                        title: 'No records found',
                        subtitle: _records.isEmpty
                            ? 'Tap “New Record” to log a workshop service or counter parts purchase.'
                            : 'Try clearing your search or switching the filter.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final record = filtered[i];
                          final isService = record.type == 'service';
                          final color = isService ? Colors.blue.shade700 : Colors.green.shade700;
                          final customerName = _customerNames[record.customerId];
                          return Card(
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: color.withValues(alpha: 0.14),
                                foregroundColor: color,
                                child: Icon(
                                  isService ? Icons.build_outlined : Icons.shopping_bag_outlined,
                                  size: 20,
                                ),
                              ),
                              title: Text(record.description, style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text(
                                [
                                  if (customerName != null && widget.customerId == null) customerName,
                                  formatDateShort(record.date),
                                  if (record.totalAmount != null) formatIdr(record.totalAmount),
                                  if (record.invoiceNumber != null && record.invoiceNumber!.isNotEmpty)
                                    '#${record.invoiceNumber}',
                                ].join(' · '),
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => RecordDetailScreen(recordId: record.id),
                                ),
                              ).then((_) => _loadRecords()),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
