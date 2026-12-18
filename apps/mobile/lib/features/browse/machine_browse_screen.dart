import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/images/image_store.dart';
import '../../core/widgets/ui_kit.dart';
import 'data/catalog_repository.dart';
import 'diagram_screen.dart';
import 'fitment_controller.dart';
import 'fitment_sheet.dart';
import 'models.dart';

/// One machine's exploded diagrams: Engine/Frame switch + search + bike fitment filter.
class MachineBrowseScreen extends StatefulWidget {
  const MachineBrowseScreen({super.key, required this.machine});

  final MachineListItem machine;

  @override
  State<MachineBrowseScreen> createState() => _MachineBrowseScreenState();
}

class _MachineBrowseScreenState extends State<MachineBrowseScreen> {
  late String _group = widget.machine.engineCount > 0 || widget.machine.frameCount == 0
      ? 'engine'
      : 'frame';
  late final Future<bool> _fitmentAvailable =
      context.read<CatalogRepository>().fitmentAvailable(widget.machine.id);
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<CatalogRepository>();
    final query = _query.trim().toLowerCase();
    final searching = query.isNotEmpty;
    final terms = query.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    bool matches(AssemblyTile a) {
      final hay = '${a.code} ${a.name}'.toLowerCase();
      return terms.every(hay.contains);
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.machine.label)),
      body: StreamBuilder<List<AssemblyTile>>(
        stream: repo.watchMachineAssemblies(widget.machine.id),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final all = snap.data!;
          final tiles = searching
              ? all.where(matches).toList()
              : all.where((a) => a.groupType == _group).toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  controller: _searchController,
                  textInputAction: TextInputAction.search,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search diagrams (e.g. E-4, Cylinder, Cover)…',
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
              if (!searching)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      segments: [
                        ButtonSegment(
                          value: 'engine',
                          label: Text('Engine (${all.where((a) => a.groupType == 'engine').length})'),
                          icon: const Icon(Icons.settings_suggest),
                        ),
                        ButtonSegment(
                          value: 'frame',
                          label: Text('Frame (${all.where((a) => a.groupType == 'frame').length})'),
                          icon: const Icon(Icons.two_wheeler),
                        ),
                      ],
                      selected: {_group},
                      onSelectionChanged: (s) => setState(() => _group = s.first),
                    ),
                  ),
                ),
              if (!searching) _fitmentChip(),
              Expanded(
                child: tiles.isEmpty
                    ? EmptyView(
                        icon: Icons.photo_library_outlined,
                        title: searching ? 'No diagrams found' : 'No $_group diagrams',
                        subtitle: searching
                            ? 'No diagrams match “${_query.trim()}”.'
                            : 'Switch to the other group or sync to fetch diagrams.',
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 220,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 0.82,
                        ),
                        itemCount: tiles.length,
                        itemBuilder: (context, i) => _AssemblyCard(tile: tiles[i]),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _fitmentChip() {
    return FutureBuilder<bool>(
      future: _fitmentAvailable,
      builder: (context, snap) {
        if (snap.data != true) return const SizedBox.shrink();
        final fitment = context.watch<FitmentController>().fitmentFor(widget.machine.id);
        void open() => showFitmentSheet(
              context,
              machineId: widget.machine.id,
              machineLabel: widget.machine.label,
            );
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Align(
            alignment: Alignment.centerLeft,
            child: fitment.isActive
                ? InputChip(
                    avatar: const Icon(Icons.filter_alt, size: 18),
                    label: Text('Bike filter: ${fitment.label}'),
                    onPressed: open,
                    onDeleted: () => context.read<FitmentController>().clear(widget.machine.id),
                    deleteButtonTooltipMessage: 'Clear',
                  )
                : ActionChip(
                    avatar: const Icon(Icons.tune, size: 18),
                    label: const Text("Filter by customer's bike (variant / serial)"),
                    onPressed: open,
                  ),
          ),
        );
      },
    );
  }
}

class _AssemblyCard extends StatelessWidget {
  const _AssemblyCard({required this.tile});

  final AssemblyTile tile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => DiagramScreen(assemblyId: tile.id)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _DiagramThumb(assemblyId: tile.id, hasImage: tile.hasImage)),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tile.code,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    tile.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiagramThumb extends StatelessWidget {
  const _DiagramThumb({required this.assemblyId, required this.hasImage});

  final String assemblyId;
  final bool hasImage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final placeholder = Container(
      color: theme.colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            hasImage ? Icons.image_outlined : Icons.list_alt_outlined,
            size: 28,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 4),
          Text(
            hasImage ? 'Tap to load' : 'Parts list',
            style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
    if (!hasImage) return placeholder;
    return FutureBuilder<File>(
      future: context.read<ImageStore>().fileFor(assemblyId),
      builder: (context, snap) {
        final file = snap.data;
        if (file == null || !file.existsSync()) return placeholder;
        return Container(
          color: Colors.white,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(6),
          child: Image.file(file, fit: BoxFit.contain, cacheWidth: 440),
        );
      },
    );
  }
}
