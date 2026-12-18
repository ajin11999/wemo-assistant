import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:provider/provider.dart';

import '../../core/connectivity/connectivity_controller.dart';
import '../browse/diagram_screen.dart';
import '../search/part_detail_screen.dart';
import 'assistant_controller.dart';
import 'models.dart';

/// Read-only, online-only AI assistant: the clerk describes a vague/broken part
/// and gets an answer grounded in the catalog. It can never modify catalog data.
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  int _lastMessageCount = 0;
  bool _lastSending = false;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _send([String? text]) {
    final t = (text ?? _input.text).trim();
    if (t.isEmpty) return;
    if (text == null) _input.clear();
    context.read<AssistantController>().send(t);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<AssistantController>();
    final online = context.watch<ConnectivityController>().online;

    // Only auto-scroll when chat content actually changes (not on connectivity probes).
    if (c.messages.length != _lastMessageCount || c.sending != _lastSending) {
      _lastMessageCount = c.messages.length;
      _lastSending = c.sending;
      if (c.messages.isNotEmpty) _scrollToBottom();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Assistant'),
        actions: [
          if (c.messages.isNotEmpty)
            IconButton(
              tooltip: 'Clear chat',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => context.read<AssistantController>().clear(),
            ),
        ],
      ),
      body: Column(
        children: [
          if (online == false)
            _OfflineBanner(onRetry: () => context.read<ConnectivityController>().probe()),
          Expanded(
            child: c.messages.isEmpty
                ? _EmptyState(onPrompt: _send, enabled: online != false)
                : ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(14),
                    itemCount: c.messages.length + (c.sending ? 1 : 0),
                    itemBuilder: (context, i) {
                      if (i >= c.messages.length) return const _ThinkingBubble();
                      return _MessageBubble(
                        message: c.messages[i],
                        onRetry: c.messages[i].isError && i == c.messages.length - 1
                            ? () => context.read<AssistantController>().retry()
                            : null,
                      );
                    },
                  ),
          ),
          _InputBar(
            controller: _input,
            enabled: online != false,
            sending: c.sending,
            onSend: _send,
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, this.onRetry});
  final ChatMessage message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = message.role == ChatRole.user;
    final bg = message.isError
        ? theme.colorScheme.errorContainer
        : isUser
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.surfaceContainerHighest;
    final fg = message.isError
        ? theme.colorScheme.onErrorContainer
        : isUser
            ? theme.colorScheme.onPrimaryContainer
            : theme.colorScheme.onSurface;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.84),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.role == ChatRole.assistant && !message.isError)
              _AssistantMarkdown(text: message.text, color: fg)
            else
              SelectableText(message.text, style: TextStyle(color: fg)),
            if (onRetry != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onRetry,
                  icon: Icon(Icons.refresh, size: 18, color: fg),
                  label: Text('Retry', style: TextStyle(color: fg)),
                ),
              ),
            if (message.citations.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final cit in message.citations) _CitationChip(citation: cit),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CitationChip extends StatelessWidget {
  const _CitationChip({required this.citation});

  final ChatCitation citation;

  @override
  Widget build(BuildContext context) {
    final c = citation;
    final (IconData icon, String label, Widget screen) = switch (c) {
      PartCitation() => (
        Icons.open_in_new,
        c.primaryNumber == null ? c.name : '${c.name} · ${c.primaryNumber}',
        PartDetailScreen(partId: c.partId),
      ),
      AssemblyCitation() => (
        Icons.image_outlined,
        '${c.code} · ${c.name}',
        DiagramScreen(assemblyId: c.assemblyId),
      ),
    };
    return ActionChip(
      avatar: Icon(icon, size: 16),
      label: Text(label),
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => screen),
      ),
    );
  }
}

class _AssistantMarkdown extends StatelessWidget {
  const _AssistantMarkdown({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(color: color);
    final codeBg = color.withValues(alpha: 0.10);
    final sheet = MarkdownStyleSheet.fromTheme(theme).copyWith(
      p: base,
      listBullet: base,
      strong: base.copyWith(fontWeight: FontWeight.bold),
      em: base.copyWith(fontStyle: FontStyle.italic),
      a: base.copyWith(decoration: TextDecoration.underline),
      blockquote: base,
      code: base.copyWith(fontFamily: 'monospace', backgroundColor: codeBg, height: 1.35),
      codeblockDecoration: BoxDecoration(
        color: codeBg,
        borderRadius: BorderRadius.circular(6),
      ),
      blockquoteDecoration: BoxDecoration(
        border: Border(left: BorderSide(color: color.withValues(alpha: 0.35), width: 3)),
      ),
      blockSpacing: 6,
      listIndent: 20,
    );
    return MarkdownBody(
      data: text,
      selectable: true,
      styleSheet: sheet,
      fitContent: true,
    );
  }
}

class _ThinkingBubble extends StatelessWidget {
  const _ThinkingBubble();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 10),
            Text(
              'Looking up the catalog…',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.enabled,
    required this.sending,
    required this.onSend,
  });
  final TextEditingController controller;
  final bool enabled;
  final bool sending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                key: const Key('assistantInput'),
                controller: controller,
                enabled: enabled,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => sending ? null : onSend(),
                decoration: InputDecoration(
                  hintText: enabled
                      ? 'Describe the part, or paste a number…'
                      : 'Offline — use Search or Browse instead',
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: (sending || !enabled) ? null : onSend,
              icon: const Icon(Icons.send),
            ),
          ],
        ),
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            Icon(Icons.cloud_off, size: 18, color: scheme.onErrorContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Offline — the assistant needs internet. Search & Browse still work offline.',
                style: TextStyle(color: scheme.onErrorContainer),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onPrompt, required this.enabled});

  final void Function(String) onPrompt;
  final bool enabled;

  static const _suggestions = [
    'paking kepala silinder BeAT',
    'Kampas rem depan PCX 160, nomornya berapa?',
    'Apakah 14100-K0J-901 sama dengan 14100-K0J-900?',
    'Customer bawa part patah, tidak ada nomornya — bagaimana carinya?',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.smart_toy_outlined, size: 40, color: theme.colorScheme.primary),
            ),
            const SizedBox(height: 14),
            Text('Ask about a part', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(
              'Describe a broken or unclear part, or paste a part number. Read-only lookup — never edits catalog data.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final s in _suggestions)
                  ActionChip(
                    avatar: const Icon(Icons.chat_bubble_outline, size: 16),
                    label: Text(s),
                    onPressed: enabled ? () => onPrompt(s) : null,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
