import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/widgets/ui_kit.dart';
import '../../browse/data/catalog_repository.dart';
import '../../browse/models.dart';

/// Picker screen for searching and selecting a motorcycle from the catalog.
class MachineSearchScreen extends StatefulWidget {
  const MachineSearchScreen({super.key});

  @override
  State<MachineSearchScreen> createState() => _MachineSearchScreenState();
}

class _MachineSearchScreenState extends State<MachineSearchScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matches(MachineListItem m, String q) {
    if (q.isEmpty) return true;
    final haystack = '${m.label} ${m.yearLabel ?? ''}'.toLowerCase();
    return q.split(RegExp(r'\s+')).every(haystack.contains);
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<CatalogRepository>();
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Select Motorcycle')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search motorcycles (e.g. PCX, BeAT, Vario)…',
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
            child: StreamBuilder<List<MachineListItem>>(
              stream: repo.watchMachines(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final machines = snapshot.data!;
                if (machines.isEmpty) {
                  return const EmptyView(
                    icon: Icons.two_wheeler_outlined,
                    title: 'No motorcycles in catalog',
                    subtitle: 'Open Sync to pull your catalog first.',
                  );
                }
                final q = _query.trim().toLowerCase();
                final filtered = machines.where((m) => _matches(m, q)).toList();
                if (filtered.isEmpty) {
                  return EmptyView(
                    icon: Icons.search_off,
                    title: 'No matching motorcycles',
                    subtitle: 'No machines match “${_query.trim()}”.',
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final m = filtered[index];
                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          foregroundColor: theme.colorScheme.onPrimaryContainer,
                          child: const Icon(Icons.two_wheeler),
                        ),
                        title: Text(m.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: m.yearLabel != null ? Text(m.yearLabel!) : null,
                        onTap: () => Navigator.pop(context, m.id),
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
