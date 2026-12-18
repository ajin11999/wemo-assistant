import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/ui_kit.dart';
import '../browse/diagram_screen.dart';
import 'data/lookup_repository.dart';
import 'models.dart';
import 'recent_parts_store.dart';

class PartDetailScreen extends StatefulWidget {
  const PartDetailScreen({super.key, required this.partId});

  final String partId;

  @override
  State<PartDetailScreen> createState() => _PartDetailScreenState();
}

class _PartDetailScreenState extends State<PartDetailScreen> {
  late final Future<PartDetail?> _future;

  @override
  void initState() {
    super.initState();
    _future = context.read<LookupRepository>().partDetail(widget.partId);
    context.read<RecentPartsStore>().record(widget.partId);
  }

  void _copy(String value) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('Copied $value')));
  }

  void _openPart(String partId) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PartDetailScreen(partId: partId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Part Detail')),
      body: FutureBuilder<PartDetail?>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          final part = snap.data;
          if (part == null) {
            return const EmptyView(
              icon: Icons.error_outline,
              title: 'Part not found',
              subtitle: 'This part may have been merged or removed in a newer catalog sync.',
            );
          }
          return _content(context, part);
        },
      ),
    );
  }

  Widget _content(BuildContext context, PartDetail part) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(part.name, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
                if (part.category != null) ...[
                  const SizedBox(height: 6),
                  StatusPill(label: part.category!, color: theme.colorScheme.secondary),
                ],
                if (part.notes != null && part.notes!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(part.notes!, style: theme.textTheme.bodyMedium),
                ],
                ..._statusBanner(context, part),
              ],
            ),
          ),
        ),

        if (part.numbers.isNotEmpty) ...[
          SectionHeader(
            title: 'Part numbers',
            count: part.numbers.length,
            trailing: Text(
              'Tap to copy',
              style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < part.numbers.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _NumberTile(number: part.numbers[i], onTap: () => _copy(part.numbers[i].value)),
                ],
              ],
            ),
          ),
        ],

        if (part.colorVariants.isNotEmpty) ...[
          SectionHeader(title: 'Color variants', count: part.colorVariants.length),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < part.colorVariants.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  Builder(
                    builder: (_) {
                      final v = part.colorVariants[i];
                      return ListTile(
                        leading: const Icon(Icons.palette_outlined),
                        title: Text(
                          v.fullNumber ?? '${v.colorCode} (${v.suffixCode ?? '—'})',
                          style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
                        ),
                        subtitle: Text('${v.colorCode} · ${v.colorName}'),
                        trailing: v.fullNumber == null ? null : const Icon(Icons.copy, size: 18),
                        onTap: v.fullNumber == null ? null : () => _copy(v.fullNumber!),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ],

        if (part.aliases.isNotEmpty) ...[
          SectionHeader(title: 'Also known as', count: part.aliases.length),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [for (final a in part.aliases) Chip(label: Text(a))],
          ),
        ],

        if (part.substitutes.isNotEmpty) ...[
          SectionHeader(title: 'Substitutes', count: part.substitutes.length),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < part.substitutes.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  _substituteTile(context, part, part.substitutes[i]),
                ],
              ],
            ),
          ),
        ],

        if (part.placements.isNotEmpty) ...[
          SectionHeader(title: 'Appears in diagrams', count: part.placements.length),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < part.placements.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  Builder(
                    builder: (_) {
                      final pl = part.placements[i];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: theme.colorScheme.primaryContainer,
                          foregroundColor: theme.colorScheme.onPrimaryContainer,
                          child: Text(pl.refNo, style: const TextStyle(fontWeight: FontWeight.bold)),
                        ),
                        title: Text('${pl.assemblyCode} · ${pl.assemblyName}'),
                        subtitle: Text(
                          pl.applicability == null
                              ? pl.machineLabel
                              : '${pl.machineLabel}\nFits: ${pl.applicability}',
                        ),
                        isThreeLine: pl.applicability != null,
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => DiagramScreen(assemblyId: pl.assemblyId, highlightItemId: pl.itemId),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _statusBanner(BuildContext context, PartDetail part) {
    final theme = Theme.of(context);
    if (part.isCurrentReplacement) {
      return [
        const SizedBox(height: 12),
        InfoBanner(
          icon: Icons.verified,
          color: theme.colorScheme.primary,
          title: 'Current replacement',
          subtitle: part.numbers.isEmpty
              ? 'Preferred substitute for the linked catalog parts.'
              : 'Use this part — the ones it interchanges with are obsolete.',
        ),
      ];
    }
    SubstituteView? current;
    for (final s in part.substitutes) {
      if (s.isCurrent) {
        current = s;
        break;
      }
    }
    if (current != null) {
      final label = [
        if (current.primaryNumber != null) current.primaryNumber!,
        current.name,
      ].join(' · ');
      final currentId = current.partId;
      return [
        const SizedBox(height: 12),
        InfoBanner(
          icon: Icons.info_outline,
          color: theme.colorScheme.tertiary,
          title: current.primaryNumber == null ? 'Preferred substitute' : 'Superseded — obsolete',
          subtitle: 'Current replacement: $label',
          onTap: () => _openPart(currentId),
        ),
      ];
    }
    return const [];
  }

  Widget _substituteTile(BuildContext context, PartDetail part, SubstituteView s) {
    final theme = Theme.of(context);
    final hasNumberedReplacement = (part.isCurrentReplacement && part.numbers.isNotEmpty) ||
        part.substitutes.any((o) => o.isCurrent && o.primaryNumber != null);
    final String status;
    if (s.isCurrent) {
      status = 'Current replacement';
    } else if (hasNumberedReplacement) {
      status = 'Obsolete';
    } else {
      status = 'Interchangeable';
    }
    return ListTile(
      leading: Icon(
        s.isCurrent ? Icons.star : Icons.swap_horiz,
        color: s.isCurrent ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
      ),
      title: Text([if (s.primaryNumber != null) s.primaryNumber!, s.name].join(' · ')),
      subtitle: Text(s.note == null ? status : '$status · ${s.note}'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _openPart(s.partId),
    );
  }
}

class _NumberTile extends StatelessWidget {
  const _NumberTile({required this.number, required this.onTap});

  final PartNumberView number;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(
        number.isPrimary ? Icons.star : Icons.tag,
        color: number.isPrimary ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
      ),
      title: Text(
        number.value,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: number.isPrimary ? FontWeight.w600 : FontWeight.w400,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      subtitle: Text([number.kind, if (number.brand != null) number.brand!].join(' · ')),
      trailing: const Icon(Icons.copy, size: 18),
      onTap: onTap,
    );
  }
}
