import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/ui_kit.dart';
import 'data/lookup_repository.dart';
import 'models.dart';
import 'part_detail_screen.dart';
import 'recent_parts_store.dart';

/// Search tab: resolve any part number (dashes optional), name, or Indonesian
/// shop term to the canonical part — fully offline against the local catalog.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<PartSearchResult> _results = const [];
  bool _loading = false;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    // Update clear icon immediately while debouncing DB query.
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 220), () => _run(value));
  }

  Future<void> _run(String value) async {
    final q = value.trim();
    final repo = context.read<LookupRepository>();
    setState(() {
      _query = q;
      _loading = q.isNotEmpty;
    });
    final res = q.isEmpty ? <PartSearchResult>[] : await repo.search(q);
    if (!mounted) return;
    setState(() {
      _results = res;
      _loading = false;
    });
  }

  void _open(PartSearchResult r) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PartDetailScreen(partId: r.partId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Part Lookup')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: TextField(
              key: const Key('searchField'),
              controller: _controller,
              autofocus: false,
              textInputAction: TextInputAction.search,
              onChanged: _onChanged,
              onSubmitted: _run,
              decoration: InputDecoration(
                hintText: 'Part number, name, or term (e.g. paking, 12251)…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: 'Clear',
                        onPressed: () {
                          _controller.clear();
                          _run('');
                        },
                      ),
              ),
            ),
          ),
          Expanded(child: _resultsArea(context)),
        ],
      ),
    );
  }

  Widget _resultsArea(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_query.isEmpty) return _RecentList(onOpen: _open);
    if (_results.isEmpty) {
      return EmptyView(
        icon: Icons.search_off,
        title: 'No matches for “$_query”',
        subtitle: 'Try fewer digits (dashes are optional), a shorter name, or ask the AI Assistant.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
      itemCount: _results.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) => _ResultCard(result: _results[i], onTap: () => _open(_results[i])),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result, required this.onTap});

  final PartSearchResult result;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = result;
    final matchedElsewhere = r.matchedNumber != null && r.matchedNumber != r.primaryNumber;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.name,
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (r.primaryNumber != null)
                          StatusPill(label: r.primaryNumber!, color: theme.colorScheme.primary),
                        if (matchedElsewhere)
                          Text(
                            'matched ${r.matchedNumber}',
                            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.secondary),
                          )
                        else if (r.matchedAlias != null)
                          Text(
                            '“${r.matchedAlias}”',
                            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.secondary),
                          ),
                      ],
                    ),
                    if (r.machines != null && r.machines!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        r.machines!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentList extends StatelessWidget {
  const _RecentList({required this.onOpen});

  final void Function(PartSearchResult) onOpen;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<RecentPartsStore>();
    final ids = store.ids;
    if (ids.isEmpty) {
      return const EmptyView(
        icon: Icons.manage_search,
        title: 'Offline Part Lookup',
        subtitle: 'Type any OEM or aftermarket part number (dashes optional), English name, or local term like “paking” or “laher”.',
      );
    }
    return FutureBuilder<List<PartSearchResult>>(
      key: ValueKey(ids.join(',')),
      future: context.read<LookupRepository>().partsByIds(ids),
      builder: (context, snap) {
        final items = snap.data;
        if (items == null) return const SizedBox.shrink();
        if (items.isEmpty) {
          return const EmptyView(
            icon: Icons.manage_search,
            title: 'Offline Part Lookup',
            subtitle: 'Type any OEM or aftermarket part number (dashes optional), English name, or local term.',
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            SectionHeader(
              title: 'Recently Viewed',
              count: items.length,
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              trailing: TextButton(onPressed: store.clear, child: const Text('Clear')),
            ),
            for (final r in items) ...[
              Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  leading: const Icon(Icons.history),
                  title: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w500)),
                  subtitle: r.primaryNumber == null ? null : Text(r.primaryNumber!),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => onOpen(r),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        );
      },
    );
  }
}
