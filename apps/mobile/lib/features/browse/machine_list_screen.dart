import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/ui_kit.dart';
import 'data/catalog_repository.dart';
import 'machine_browse_screen.dart';
import 'models.dart';

/// Browse tab root: pick a motorcycle model to browse its exploded diagrams.
class MachineListScreen extends StatefulWidget {
  const MachineListScreen({super.key});

  @override
  State<MachineListScreen> createState() => _MachineListScreenState();
}

class _MachineListScreenState extends State<MachineListScreen> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _matches(MachineListItem m, String q) {
    final haystack = '${m.label} ${m.yearLabel ?? ''}'.toLowerCase();
    return q.split(RegExp(r'\s+')).every(haystack.contains);
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<CatalogRepository>();
    return Scaffold(
      appBar: AppBar(title: const Text('Browse Catalog')),
      body: StreamBuilder<List<MachineListItem>>(
        stream: repo.watchMachines(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final machines = snap.data!;
          if (machines.isEmpty) {
            return const EmptyView(
              icon: Icons.two_wheeler_outlined,
              title: 'No motorcycles synced yet',
              subtitle: 'Open the Sync tab to download your shop catalog onto this phone.',
            );
          }

          final q = _query.trim().toLowerCase();
          final filtered = q.isEmpty ? machines : machines.where((m) => _matches(m, q)).toList();

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  controller: _controller,
                  onChanged: (v) => setState(() => _query = v),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Filter motorcycles (e.g. PCX, BeAT, 2024)…',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            tooltip: 'Clear',
                            onPressed: () {
                              _controller.clear();
                              setState(() => _query = '');
                            },
                          ),
                  ),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? EmptyView(
                        icon: Icons.search_off,
                        title: 'No matching motorcycles',
                        subtitle: 'No machines match “${_query.trim()}”.',
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) => _MachineCard(machine: filtered[i]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MachineCard extends StatelessWidget {
  const _MachineCard({required this.machine});

  final MachineListItem machine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final m = machine;
    final total = m.engineCount + m.frameCount;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => MachineBrowseScreen(machine: m)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: theme.colorScheme.primaryContainer,
                foregroundColor: theme.colorScheme.onPrimaryContainer,
                child: const Icon(Icons.two_wheeler),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            m.label,
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (m.yearLabel != null) ...[
                          const SizedBox(width: 8),
                          StatusPill(label: m.yearLabel!, color: theme.colorScheme.primary),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$total diagram${total == 1 ? '' : 's'} · ${m.engineCount} Engine · ${m.frameCount} Frame',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
