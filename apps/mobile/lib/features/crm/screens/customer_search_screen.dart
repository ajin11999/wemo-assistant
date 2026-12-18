import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/db/app_database.dart' hide Color, Colors;
import '../../../core/widgets/ui_kit.dart';
import '../data/customer_repository.dart';

/// Picker screen for choosing a customer by name, phone, or tag.
class CustomerSearchScreen extends StatefulWidget {
  const CustomerSearchScreen({super.key});

  @override
  State<CustomerSearchScreen> createState() => _CustomerSearchScreenState();
}

class _CustomerSearchScreenState extends State<CustomerSearchScreen> {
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
    final repo = CustomerRepository(context.read<AppDatabase>());

    return Scaffold(
      appBar: AppBar(title: const Text('Select Customer')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search customers…',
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
          Expanded(
            child: StreamBuilder<List<Customer>>(
              stream: repo.watchAllCustomers(),
              builder: (context, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final all = snap.data!;
                final q = _query.trim().toLowerCase();
                final filtered = q.isEmpty ? all : all.where((c) => _matches(c, q)).toList();
                if (filtered.isEmpty) {
                  return const EmptyView(
                    icon: Icons.person_search_outlined,
                    title: 'No customers found',
                    subtitle: 'Try a different name or phone number.',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, i) {
                    final c = filtered[i];
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                        title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: c.phone != null ? Text(c.phone!) : null,
                        onTap: () => Navigator.pop(context, c.id),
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
