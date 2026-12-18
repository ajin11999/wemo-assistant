import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/images/image_store.dart';
import '../../core/settings/app_settings.dart';
import '../../core/widgets/ui_kit.dart';
import '../search/part_detail_screen.dart';
import '../sync/data/sync_api.dart';
import 'data/catalog_repository.dart';
import 'diagram_view.dart';
import 'fitment_controller.dart';
import 'fitment_sheet.dart';
import 'models.dart';

class DiagramScreen extends StatefulWidget {
  const DiagramScreen({super.key, required this.assemblyId, this.highlightItemId});

  final String assemblyId;

  /// When set (e.g. arriving from part detail), the matching position's dots
  /// start highlighted + zoomed-to and its part card is shown.
  final String? highlightItemId;

  @override
  State<DiagramScreen> createState() => _DiagramScreenState();
}

class _DiagramData {
  _DiagramData({
    required this.meta,
    required this.imageFile,
    required this.aspectRatio,
    required this.items,
    required this.serviceItems,
    required this.fitmentAvailable,
    required this.order,
  });
  final AssemblyMeta meta;
  final File? imageFile;
  final double aspectRatio;
  final List<DiagramItem> items;
  final List<ServiceItemView> serviceItems;
  final bool fitmentAvailable;
  final List<String> order;
}

class _DiagramScreenState extends State<DiagramScreen> {
  late String _assemblyId;
  late Future<_DiagramData?> _future;
  DiagramItem? _selected;
  Offset? _focusDot;
  int _focusTick = 0;

  @override
  void initState() {
    super.initState();
    _assemblyId = widget.assemblyId;
    _future = _load(
      context.read<CatalogRepository>(),
      context.read<ImageStore>(),
      context.read<AppSettings>(),
    );
    if (widget.highlightItemId != null) {
      final opened = _future;
      opened.then((data) {
        if (!mounted || opened != _future || data == null) return;
        for (final item in data.items) {
          if (item.itemId == widget.highlightItemId) {
            _select(item, focus: true);
            break;
          }
        }
      }, onError: (Object _) {});
    }
  }

  Future<_DiagramData?> _load(
    CatalogRepository repo,
    ImageStore store,
    AppSettings settings,
  ) async {
    final assemblyId = _assemblyId;
    final meta = await repo.assemblyMeta(assemblyId);
    if (meta == null) return null;
    final items = await repo.diagramItems(assemblyId);
    final fitmentAvailable = await repo.fitmentAvailable(meta.machineId);
    final order = await repo.assemblyOrder(meta.machineId);

    // Optional FRT labor rows — guarded so lightweight test fakes remain compatible.
    List<ServiceItemView> serviceItems = const [];
    try {
      serviceItems = await repo.assemblyServiceItems(assemblyId);
    } catch (_) {}

    final file = meta.hasImage ? await store.fileFor(assemblyId) : null;

    File? imageFile;
    var aspect = meta.aspectRatio ?? 1.0;
    if (file != null && await file.exists() && (await file.length()) > 0) {
      imageFile = file;
      if (meta.aspectRatio == null) {
        aspect = await _decodeAspect(file) ?? 1.0;
      }
    } else if (meta.hasImage) {
      // On-demand fetch fallback when image exists on server but wasn't cached yet.
      try {
        final api = SyncApi(baseUrl: settings.baseUrl, apiKey: settings.apiKey);
        try {
          final bytes = await api.fetchImage(assemblyId);
          if (bytes != null && bytes.isNotEmpty) {
            await store.write(assemblyId, bytes);
            final saved = await store.fileFor(assemblyId);
            if (await saved.exists()) {
              imageFile = saved;
              if (meta.aspectRatio == null) {
                aspect = await _decodeAspect(saved) ?? 1.0;
              }
            }
          }
        } finally {
          api.dispose();
        }
      } catch (_) {
        // Offline/network error: fall back cleanly to placeholder.
      }
    }
    return _DiagramData(
      meta: meta,
      imageFile: imageFile,
      aspectRatio: aspect,
      items: items,
      serviceItems: serviceItems,
      fitmentAvailable: fitmentAvailable,
      order: order,
    );
  }

  Future<double?> _decodeAspect(File f) async {
    try {
      final codec = await ui.instantiateImageCodec(await f.readAsBytes());
      try {
        final image = (await codec.getNextFrame()).image;
        final aspect = image.width / image.height;
        image.dispose();
        return aspect;
      } finally {
        codec.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  void _select(DiagramItem item, {bool focus = false}) {
    setState(() {
      _selected = item;
      if (focus) {
        _focusDot = item.centers.firstOrNull;
        _focusTick++;
      }
    });
  }

  void _goTo(String assemblyId) {
    setState(() {
      _assemblyId = assemblyId;
      _selected = null;
      _focusDot = null;
      _future = _load(
        context.read<CatalogRepository>(),
        context.read<ImageStore>(),
        context.read<AppSettings>(),
      );
    });
  }

  void _openFitmentSheet(_DiagramData data) {
    showFitmentSheet(
      context,
      machineId: data.meta.machineId,
      machineLabel: data.meta.machineLabel,
    );
  }

  void _openPartsList(_DiagramData data, Fitment fitment) {
    final items = data.items.toList()..sort((a, b) => compareRefNo(a.refNo, b.refNo));
    final hasLabor = data.serviceItems.isNotEmpty;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.92,
        builder: (context, scrollController) {
          final theme = Theme.of(context);
          return ListView(
            controller: scrollController,
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${data.meta.code} · Parts (${items.length})',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (fitment.isActive) StatusPill(label: fitment.label, color: theme.colorScheme.primary),
                  ],
                ),
              ),
              for (final item in items)
                Builder(
                  builder: (context) {
                    final dimmed = fitment.isActive && !item.appliesTo(fitment);
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: item.itemId == _selected?.itemId
                            ? theme.colorScheme.error
                            : dimmed
                                ? theme.colorScheme.outline
                                : theme.colorScheme.primary,
                        foregroundColor: Colors.white,
                        child: Text(item.refNo, style: const TextStyle(fontWeight: FontWeight.bold)),
                      ),
                      title: Text(
                        item.partName ?? 'Unnamed part',
                        style: dimmed ? TextStyle(color: theme.colorScheme.outline) : null,
                      ),
                      subtitle: Text(
                        [_numbersSummary(item, fitment), if (item.centers.isEmpty) 'No mapped dot'].join(' · '),
                        style: dimmed ? TextStyle(color: theme.colorScheme.outline) : null,
                      ),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        _select(item, focus: true);
                      },
                    );
                  },
                ),
              if (hasLabor) ...[
                const Divider(height: 24),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Text(
                    'Workshop Labor / FRT (${data.serviceItems.length})',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                for (final svc in data.serviceItems)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.schedule_outlined),
                    title: Text(svc.name),
                    subtitle: svc.note != null ? Text(svc.note!) : null,
                    trailing: svc.frtHours != null
                        ? StatusPill(
                            label: '${svc.frtHours!.toStringAsFixed(1)} h',
                            color: theme.colorScheme.secondary,
                          )
                        : null,
                  ),
              ],
            ],
          );
        },
      ),
    );
  }

  String _numbersSummary(DiagramItem item, Fitment fitment) {
    if (item.resolutions.isEmpty) return item.primaryNumber ?? 'No part number';
    final applicable = fitment.isActive
        ? item.resolutions.where((r) => r.appliesTo(fitment)).toList()
        : item.resolutions;
    if (applicable.isEmpty) return 'Not used on ${fitment.label}';
    final values = {
      for (final r in applicable)
        if (r.partNumberValue != null) r.partNumberValue!,
    };
    if (values.isEmpty) return 'No part number';
    return values.join(', ');
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_DiagramData?>(
      future: _future,
      builder: (context, snap) {
        final data = snap.connectionState == ConnectionState.done ? snap.data : null;
        final title = data == null ? 'Diagram' : '${data.meta.code} · ${data.meta.name}';
        final fitment = data == null
            ? const Fitment()
            : context.watch<FitmentController>().fitmentFor(data.meta.machineId);
        return Scaffold(
          appBar: AppBar(
            title: Text(title),
            actions: [
              if (data != null && data.items.isNotEmpty)
                IconButton(
                  tooltip: 'Parts list',
                  icon: const Icon(Icons.format_list_numbered),
                  onPressed: () => _openPartsList(data, fitment),
                ),
              if (data != null && data.fitmentAvailable)
                IconButton(
                  tooltip: "Customer's bike (variant / serial)",
                  icon: fitment.isActive
                      ? Badge(
                          backgroundColor: Theme.of(context).colorScheme.error,
                          smallSize: 8,
                          child: const Icon(Icons.filter_alt),
                        )
                      : const Icon(Icons.filter_alt_outlined),
                  onPressed: () => _openFitmentSheet(data),
                ),
            ],
          ),
          body: switch (snap.connectionState) {
            ConnectionState.done when snap.hasError => Center(
              child: TextButton.icon(
                icon: const Icon(Icons.refresh),
                label: const Text('Could not load diagram. Retry'),
                onPressed: () => _goTo(_assemblyId),
              ),
            ),
            ConnectionState.done when data == null => const _Centered('Assembly not found.'),
            ConnectionState.done => _body(data!, fitment),
            _ => const Center(child: CircularProgressIndicator()),
          },
        );
      },
    );
  }

  Widget _body(_DiagramData data, Fitment fitment) {
    final theme = Theme.of(context);
    final dimmed = <String>{
      if (fitment.isActive)
        for (final item in data.items)
          if (!item.appliesTo(fitment)) item.itemId,
    };
    final mappedCount = data.items.where((it) => it.centers.isNotEmpty).length;
    final unmappedCount = data.items.length - mappedCount;

    return Column(
      children: [
        if (fitment.isActive) _FitmentBanner(fitment: fitment, data: data),
        if (data.imageFile != null && data.items.isNotEmpty && unmappedCount > 0)
          Material(
            color: theme.colorScheme.surfaceContainerHigh,
            child: InkWell(
              onTap: () => _openPartsList(data, fitment),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    Icon(Icons.format_list_numbered, size: 16, color: theme.colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        mappedCount == 0
                            ? 'No dots mapped on this diagram yet — tap to view all ${data.items.length} parts'
                            : '$unmappedCount part${unmappedCount == 1 ? '' : 's'} not mapped as dots — tap for full parts list',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    Icon(Icons.chevron_right, size: 18, color: theme.colorScheme.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: data.imageFile == null
              ? EmptyView(
                  icon: data.meta.hasImage ? Icons.cloud_download_outlined : Icons.list_alt_outlined,
                  title: data.meta.hasImage
                      ? 'Diagram image not cached yet'
                      : 'Table-only assembly (no image)',
                  subtitle: data.meta.hasImage
                      ? 'Download the image when online, or open the Parts List to inspect all ${data.items.length} parts.'
                      : 'This catalog section lists parts without an exploded drawing.',
                  action: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (data.items.isNotEmpty)
                        FilledButton.icon(
                          icon: const Icon(Icons.format_list_numbered),
                          label: Text('Open Parts List (${data.items.length})'),
                          onPressed: () => _openPartsList(data, fitment),
                        ),
                      if (data.meta.hasImage) ...[
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.download),
                          label: const Text('Download Diagram'),
                          onPressed: () {
                            setState(() {
                              _future = _load(
                                context.read<CatalogRepository>(),
                                context.read<ImageStore>(),
                                context.read<AppSettings>(),
                              );
                            });
                          },
                        ),
                      ],
                    ],
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.all(8),
                  child: DiagramView(
                    key: ValueKey(_assemblyId),
                    image: data.imageFile!,
                    aspectRatio: data.aspectRatio,
                    items: data.items,
                    selectedItemId: _selected?.itemId,
                    dimmedItemIds: dimmed,
                    focusDot: _focusDot,
                    focusTick: _focusTick,
                    onTapDot: (d) => _select(d),
                  ),
                ),
        ),
        if (_selected != null)
          _SelectedItemCard(
            item: _selected!,
            fitment: fitment,
            onClose: () => setState(() => _selected = null),
            onOpenPart: _selected!.basePartId == null
                ? null
                : () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PartDetailScreen(partId: _selected!.basePartId!),
                      ),
                    ),
          )
        else
          _PrevNextStrip(data: data, onGo: _goTo),
      ],
    );
  }
}

class _PrevNextStrip extends StatelessWidget {
  const _PrevNextStrip({required this.data, required this.onGo});

  final _DiagramData data;
  final ValueChanged<String> onGo;

  @override
  Widget build(BuildContext context) {
    final order = data.order;
    final index = order.indexOf(data.meta.id);
    if (order.length < 2 || index < 0) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            IconButton(
              tooltip: 'Previous diagram',
              icon: const Icon(Icons.chevron_left),
              onPressed: index > 0 ? () => onGo(order[index - 1]) : null,
            ),
            Expanded(
              child: Text(
                '${index + 1} / ${order.length}',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
            IconButton(
              tooltip: 'Next diagram',
              icon: const Icon(Icons.chevron_right),
              onPressed: index < order.length - 1 ? () => onGo(order[index + 1]) : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _FitmentBanner extends StatelessWidget {
  const _FitmentBanner({required this.fitment, required this.data});

  final Fitment fitment;
  final _DiagramData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.secondaryContainer,
      child: InkWell(
        onTap: () => showFitmentSheet(
          context,
          machineId: data.meta.machineId,
          machineLabel: data.meta.machineLabel,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
          child: Row(
            children: [
              Icon(Icons.filter_alt, size: 16, color: theme.colorScheme.onSecondaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Showing parts for ${fitment.label}',
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSecondaryContainer),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 16),
                visualDensity: VisualDensity.compact,
                tooltip: 'Clear',
                onPressed: () => context.read<FitmentController>().clear(data.meta.machineId),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SelectedItemCard extends StatelessWidget {
  const _SelectedItemCard({
    required this.item,
    required this.fitment,
    required this.onClose,
    this.onOpenPart,
  });

  final DiagramItem item;
  final Fitment fitment;
  final VoidCallback onClose;
  final VoidCallback? onOpenPart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      elevation: 8,
      child: SafeArea(
        top: false,
        child: InkWell(
          onTap: onOpenPart,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: theme.colorScheme.error,
                  foregroundColor: Colors.white,
                  child: Text(item.refNo, style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.partName ?? 'Unnamed part',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      ..._numbers(theme),
                      if (onOpenPart != null) ...[
                        const SizedBox(height: 6),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Tap for full detail',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(Icons.chevron_right, size: 16, color: theme.colorScheme.primary),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(icon: const Icon(Icons.close), onPressed: onClose, tooltip: 'Clear'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _numbers(ThemeData theme) {
    if (item.resolutions.isEmpty) {
      return [
        Text(
          item.primaryNumber ?? 'No part number',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ];
    }

    final applicable =
        fitment.isActive ? item.resolutions.where((r) => r.appliesTo(fitment)).toList() : item.resolutions;

    if (applicable.isEmpty) {
      return [
        Text(
          'Not used on ${fitment.label}',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.error,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        for (final r in item.resolutions) _resolutionLine(theme, r, dimmed: true),
      ];
    }
    return [
      for (final r in applicable)
        _resolutionLine(theme, r, dimmed: false, showLabel: !fitment.isActive || applicable.length > 1),
    ];
  }

  Widget _resolutionLine(
    ThemeData theme,
    ItemResolutionView r, {
    required bool dimmed,
    bool showLabel = true,
  }) {
    final color = dimmed ? theme.colorScheme.outline : theme.colorScheme.onSurfaceVariant;
    final label = r.label;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: r.partNumberValue ?? 'No part number',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: dimmed ? theme.colorScheme.outline : theme.colorScheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            if (r.qty != 1)
              TextSpan(
                text: '  ×${r.qty}',
                style: theme.textTheme.bodySmall?.copyWith(color: color),
              ),
            if (showLabel && label != null)
              TextSpan(
                text: '  $label',
                style: theme.textTheme.bodySmall?.copyWith(color: color),
              ),
          ],
        ),
      ),
    );
  }
}

class _Centered extends StatelessWidget {
  const _Centered(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
  }
}
