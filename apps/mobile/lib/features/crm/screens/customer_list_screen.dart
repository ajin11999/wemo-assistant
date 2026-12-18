import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/db/app_database.dart' hide Color, Colors;
import '../../../core/widgets/ui_kit.dart';
import '../data/customer_repository.dart';
import 'customer_detail_screen.dart';
import 'customer_edit_screen.dart';
import 'record_list_screen.dart';
import 'warranties_screen.dart';

/// CRM tab root: live list of customers (reactive to edits & sync), with quick
/// access to All Records and Expiring Warranties.
class CustomerListScreen extends StatefulWidget {
  const CustomerListScreen({super.key});

  @override
  State<CustomerListScreen> createState() => _CustomerListScreenState();
}

class _CustomerListScreenState extends State<CustomerListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matches(Customer c, String q) {
    final hay =
        '${c.name} ${c.phone ?? ''} ${c.phoneAlt ?? ''} ${c.email ?? ''} ${c.tag ?? ''} ${c.address ?? ''}'
            .toLowerCase();
    return q.split(RegExp(r'\s+')).every(hay.contains);
  }

  @override
  Widget build(BuildContext context) {
    final db = context.read<AppDatabase>();
    final repo = CustomerRepository(db);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Workshop CRM'),
        actions: [
          IconButton(
            tooltip: 'All Records',
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const RecordListScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Expiring Warranties',
            icon: const Icon(Icons.verified_user_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const WarrantiesScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CustomerEditScreen()),
        ),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('New Customer'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search customers by name, phone, or tag…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: 'Clear',
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Customer>>(
              stream: repo.watchAllCustomers(),
              builder: (context, snap) {
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final all = snap.data!;
                if (all.isEmpty) {
                  return EmptyView(
                    icon: Icons.people_outline,
                    title: 'No customers yet',
                    subtitle: 'Add your first customer to track their motorcycles, service history, and warranties.',
                    action: FilledButton.icon(
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('Add Customer'),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const CustomerEditScreen()),
                      ),
                    ),
                  );
                }

                final q = _query.trim().toLowerCase();
                final filtered = q.isEmpty ? all : all.where((c) => _matches(c, q)).toList();

                if (filtered.isEmpty) {
                  return EmptyView(
                    icon: Icons.search_off,
                    title: 'No matching customers',
                    subtitle: 'No customers match “${_query.trim()}”.',
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final customer = filtered[index];
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          foregroundColor: theme.colorScheme.onPrimaryContainer,
                          child: Text(
                            customer.name.isNotEmpty ? customer.name[0].toUpperCase() : '?',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                customer.name,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (customer.tag != null && customer.tag!.trim().isNotEmpty) ...[
                              const SizedBox(width: 8),
                              StatusPill(label: customer.tag!.trim(), color: theme.colorScheme.primary),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          [
                            if (customer.phone != null && customer.phone!.isNotEmpty) customer.phone!,
                            if (customer.address != null && customer.address!.isNotEmpty) customer.address!,
                          ].join(' · ').isEmpty
                              ? 'Tap to view bikes & history'
                              : [
                                  if (customer.phone != null && customer.phone!.isNotEmpty) customer.phone!,
                                  if (customer.address != null && customer.address!.isNotEmpty) customer.address!,
                                ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CustomerDetailScreen(customerId: customer.id),
                          ),
                        ),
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
