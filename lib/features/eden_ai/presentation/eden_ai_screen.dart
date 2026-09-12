import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/providers/authentication_providers.dart';
import '../../../app/providers/eden_ai_providers.dart';
import '../../../core/constants/app_config.dart';
import '../data/eden_ai_conversation_repository.dart';
import '../../authentication/domain/authentication_state.dart';
import '../domain/eden_ai_models.dart';
import 'eden_ai_controller.dart';

class EdenAiScreen extends ConsumerStatefulWidget {
  const EdenAiScreen({super.key, this.contextLabel, this.conversationId});

  final String? contextLabel;
  final String? conversationId;

  @override
  ConsumerState<EdenAiScreen> createState() => _EdenAiScreenState();
}

class _EdenAiScreenState extends ConsumerState<EdenAiScreen> {
  final _inputController = TextEditingController();
  final _inputFocusNode = FocusNode();

  EdenAiChatArguments get _arguments => EdenAiChatArguments(contextLabel: widget.contextLabel, conversationId: widget.conversationId);

  @override
  void dispose() {
    _inputController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authenticationStateProvider);
    if (authState.status != AuthenticationStatus.authenticated) return _AuthenticationGate(state: authState);
    if (!AppConfig.hasEdenGatewayConfig) return const _ConfigurationGate();
    final chat = ref.watch(edenAiChatProvider(_arguments));
    final controller = ref.read(edenAiChatProvider(_arguments).notifier);
    final translations = ref.watch(edenAiTranslationsProvider);
    final savedTranslation = ref.watch(edenAiTranslationPreferenceProvider).valueOrNull;
    final availableTranslations = translations.valueOrNull ?? const <String>[];
    if (chat.translation == null && availableTranslations.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => controller.setTranslation(savedTranslation != null && availableTranslations.contains(savedTranslation) ? savedTranslation : availableTranslations.first));
    }
    return Scaffold(
      appBar: AppBar(
        title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Eden AI', style: TextStyle(fontWeight: FontWeight.w800)),
          Text('Bible Research Assistant', style: TextStyle(fontSize: 12, fontWeight: FontWeight.normal)),
        ]),
        actions: [IconButton(tooltip: 'Conversation history', onPressed: _showHistory, icon: const Icon(Icons.history_rounded)), PopupMenuButton<String>(tooltip: 'Eden AI options', onSelected: (value) { if (value == 'incognito') controller.setIncognito(!chat.isIncognito); }, itemBuilder: (_) => [CheckedPopupMenuItem(value: 'incognito', checked: chat.isIncognito, child: const Text('Incognito mode'))])],
      ),
      body: Column(children: [
        if (chat.isPreparingContext) const LinearProgressIndicator(),
        _ModeSelector(mode: chat.mode, onChanged: controller.setMode),
        _TranslationSelector(selected: chat.translation, translations: translations.value ?? const [], onChanged: (value) { controller.setTranslation(value); if (value != null) ref.read(edenAiPreferencesProvider).setTranslation(value); }),
        _StudyContextControl(state: chat, onChanged: controller.setStudyContext),
        if (chat.isIncognito) const _IncognitoNotice(),
        if (chat.context.isNotEmpty) _ContextStrip(items: chat.context),
        Expanded(child: _ConversationList(state: chat, onCitationTap: _openCitation, onRetry: controller.retryLast)),
        if (chat.researchTrail.isNotEmpty) _ResearchTrail(steps: chat.researchTrail),
        if (chat.errorMessage != null) _ErrorBanner(message: chat.errorMessage!, onRetry: controller.retryLast),
        _Composer(controller: _inputController, focusNode: _inputFocusNode, enabled: !chat.isLoading && !chat.isPreparingContext, isLoading: chat.isLoading, onCancel: controller.cancelGeneration, onSubmit: _submit),
      ]),
    );
  }

  Future<void> _submit() async {
    final prompt = _inputController.text.trim();
    if (prompt.isEmpty) return;
    await ref.read(edenAiChatProvider(_arguments).notifier).submit(prompt);
    if (!mounted) return;
    final result = ref.read(edenAiChatProvider(_arguments));
    if (result.errorMessage == null) _inputController.clear();
    _inputFocusNode.requestFocus();
  }

  void _openCitation(String reference) {
    final match = RegExp(r'^(.+?)\s+(\d+):(\d+)$').firstMatch(reference.trim());
    if (match == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This Scripture reference is not available for direct navigation.')));
      return;
    }
    context.push(Uri(path: '/bible/explorer', queryParameters: {'book': match.group(1)!, 'chapter': match.group(2)!, 'verse': match.group(3)!}).toString());
  }

  Future<void> _showHistory() async {
    final conversations = await ref.read(edenAiConversationRepositoryProvider).getConversations();
    if (!mounted) return;
    await showModalBottomSheet<void>(context: context, showDragHandle: true, builder: (sheetContext) => SafeArea(child: conversations.isEmpty
        ? const Padding(padding: EdgeInsets.all(24), child: Text('No saved conversations yet.'))
        : ListView(shrinkWrap: true, children: [for (final conversation in conversations) ListTile(
            leading: const Icon(Icons.forum_outlined), title: Text(conversation.title, maxLines: 1, overflow: TextOverflow.ellipsis), subtitle: Text(conversation.mode.name),
            onTap: () { Navigator.pop(sheetContext); context.go(Uri(path: '/eden-ai', queryParameters: {'conversation': conversation.id}).toString()); },
            trailing: PopupMenuButton<String>(onSelected: (action) async { if (action == 'rename') await _renameConversation(conversation); if (action == 'delete') await _deleteConversation(conversation); }, itemBuilder: (_) => const [PopupMenuItem(value: 'rename', child: Text('Rename')), PopupMenuItem(value: 'delete', child: Text('Delete'))]),
          )])));
  }

  Future<void> _renameConversation(EdenConversation conversation) async {
    final titleController = TextEditingController(text: conversation.title);
    await showDialog<void>(context: context, builder: (dialogContext) => AlertDialog(title: const Text('Rename conversation'), content: TextField(controller: titleController, autofocus: true, decoration: const InputDecoration(labelText: 'Title')), actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')), FilledButton(onPressed: () async { final title = titleController.text.trim(); if (title.isNotEmpty) await ref.read(edenAiConversationRepositoryProvider).renameConversation(conversation.id, title); if (dialogContext.mounted) Navigator.pop(dialogContext); }, child: const Text('Rename'))]));
    titleController.dispose();
  }

  Future<void> _deleteConversation(EdenConversation conversation) async {
    await ref.read(edenAiConversationRepositoryProvider).deleteConversation(conversation.id);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Conversation deleted.')));
  }
}

class _AuthenticationGate extends StatelessWidget {
  const _AuthenticationGate({required this.state});

  final AuthenticationState state;

  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Eden AI')), body: ListView(padding: const EdgeInsets.all(24), children: [
    const Text('Eden AI requires an account', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
    const SizedBox(height: 8), const Text('Sign in to use the secure AI gateway and keep your study conversations connected to your account.'), const SizedBox(height: 20),
    FilledButton.icon(onPressed: () => context.push('/auth/register'), icon: const Icon(Icons.person_add_alt_1_rounded), label: const Text('Create an Eden account')),
    OutlinedButton.icon(onPressed: () => context.push('/auth/login'), icon: const Icon(Icons.login_rounded), label: const Text('Sign in')),
    if (state.message != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(state.message!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
  ]));
}

class _ConfigurationGate extends StatelessWidget {
  const _ConfigurationGate();

  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Eden AI')), body: const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('The Eden AI gateway is not configured for this build.'))));
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({required this.mode, required this.onChanged});

  final EdenAiMode mode;
  final ValueChanged<EdenAiMode> onChanged;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 4), child: DropdownButtonFormField<EdenAiMode>(initialValue: mode, decoration: const InputDecoration(labelText: 'Study mode', prefixIcon: Icon(Icons.tune_rounded)), items: [for (final item in EdenAiMode.values) DropdownMenuItem(value: item, child: Text(_modeLabel(item)))], onChanged: (value) { if (value != null) onChanged(value); }));
}

class _ConversationList extends StatelessWidget {
  const _ConversationList({required this.state, required this.onCitationTap, required this.onRetry});

  final EdenAiChatState state;
  final ValueChanged<String> onCitationTap;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (state.messages.isEmpty) return const Center(child: Padding(padding: EdgeInsets.all(28), child: Text('Ask a question about Scripture to begin.', textAlign: TextAlign.center)));
    return ListView.builder(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), itemCount: state.messages.length, itemBuilder: (context, index) {
      final message = state.messages[index];
      return _MessageBubble(message: message, citations: message.citations, onCitationTap: onCitationTap, onRetry: message.status == EdenAiMessageStatus.failed ? onRetry : null);
    });
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.citations, required this.onCitationTap, this.onRetry});

  final EdenAiChatMessage message;
  final List<EdenAiCitation> citations;
  final ValueChanged<String> onCitationTap;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final color = message.fromUser ? Theme.of(context).colorScheme.primaryContainer : Theme.of(context).colorScheme.surfaceContainerHighest;
    return Align(alignment: message.fromUser ? Alignment.centerRight : Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: Card(color: color, child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(message.fromUser ? 'You' : 'Eden AI', style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)), const SizedBox(height: 6),
      if (message.text.isEmpty && message.status == EdenAiMessageStatus.streaming) const LinearProgressIndicator() else SelectableText(message.text),
      if (!message.fromUser && message.text.isNotEmpty) Align(alignment: Alignment.centerRight, child: IconButton(tooltip: 'Copy response', onPressed: () { Clipboard.setData(ClipboardData(text: message.text)); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Response copied.'))); }, icon: const Icon(Icons.copy_rounded, size: 18))),
      if (!message.fromUser && citations.isNotEmpty) _CitationRow(citations: citations, onTap: onCitationTap),
      if (message.status == EdenAiMessageStatus.failed) Row(children: [const Expanded(child: Text('This response failed.')), TextButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh_rounded), label: const Text('Retry'))]),
    ])))));
  }
}

class _CitationRow extends StatelessWidget {
  const _CitationRow({required this.citations, required this.onTap});

  final List<EdenAiCitation> citations;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top: 10), child: Wrap(spacing: 6, runSpacing: 4, children: [for (final citation in citations) ActionChip(label: Text('${citation.displayReference}${citation.verified ? ' ✓' : ''}'), avatar: const Icon(Icons.menu_book_rounded, size: 16), onPressed: citation.verified ? () => onTap(citation.reference) : null)]));
}

class _TranslationSelector extends StatelessWidget {
  const _TranslationSelector({required this.selected, required this.translations, required this.onChanged});

  final String? selected;
  final List<String> translations;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    if (translations.isEmpty) return const SizedBox.shrink();
    final value = selected != null && translations.contains(selected) ? selected : translations.first;
    return Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 4), child: DropdownButtonFormField<String>(initialValue: value, decoration: const InputDecoration(labelText: 'Bible translation', prefixIcon: Icon(Icons.menu_book_rounded)), items: [for (final translation in translations) DropdownMenuItem(value: translation, child: Text(translation))], onChanged: onChanged));
  }
}

class _StudyContextControl extends StatelessWidget {
  const _StudyContextControl({required this.state, required this.onChanged});

  final EdenAiChatState state;
  final void Function({bool? notes, bool? bookmarks, bool? highlights}) onChanged;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: const Text('Study context'),
    subtitle: const Text('Private material is sent only when enabled.'),
    leading: const Icon(Icons.lock_outline_rounded),
    children: [
      CheckboxListTile(value: state.useNotes, onChanged: (value) => onChanged(notes: value), title: const Text('Use my notes'), secondary: const Icon(Icons.notes_outlined)),
      CheckboxListTile(value: state.useBookmarks, onChanged: (value) => onChanged(bookmarks: value), title: const Text('Use my bookmarks'), secondary: const Icon(Icons.bookmark_outline_rounded)),
      CheckboxListTile(value: state.useHighlights, onChanged: (value) => onChanged(highlights: value), title: const Text('Use my highlights'), secondary: const Icon(Icons.highlight_outlined)),
    ],
  );
}

class _Composer extends StatelessWidget {
  const _Composer({required this.controller, required this.focusNode, required this.enabled, required this.isLoading, required this.onCancel, required this.onSubmit});

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final bool isLoading;
  final VoidCallback onCancel;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) => Material(color: Theme.of(context).colorScheme.surface, elevation: 8, child: Padding(padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + MediaQuery.viewInsetsOf(context).bottom), child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
    Expanded(child: TextField(controller: controller, focusNode: focusNode, enabled: enabled, minLines: 1, maxLines: 5, maxLength: 12000, decoration: const InputDecoration(hintText: 'Ask Eden AI about Scripture...', labelText: 'Question', border: OutlineInputBorder(), counterText: ''))),
    const SizedBox(width: 8), if (isLoading) IconButton.filled(tooltip: 'Stop generating', onPressed: onCancel, icon: const Icon(Icons.stop_rounded)) else ValueListenableBuilder<TextEditingValue>(valueListenable: controller, builder: (_, value, __) => Semantics(label: 'Send question', button: true, child: IconButton.filled(tooltip: 'Send question', onPressed: enabled && value.text.trim().isNotEmpty ? onSubmit : null, icon: const Icon(Icons.arrow_upward_rounded)))),
  ])));
}

class _ResearchTrail extends StatelessWidget {
  const _ResearchTrail({required this.steps});

  final List<String> steps;

  @override
  Widget build(BuildContext context) => ExpansionTile(title: const Text('Research Trail'), leading: const Icon(Icons.account_tree_outlined), initiallyExpanded: true, children: [for (final step in steps) ListTile(dense: true, leading: const Icon(Icons.check_circle_outline_rounded, size: 18), title: Text(step))]);
}

class _ContextStrip extends StatelessWidget {
  const _ContextStrip({required this.items});

  final List<EdenAiContextItem> items;

  @override
  Widget build(BuildContext context) => ExpansionTile(title: Text('Sources (${items.length})'), leading: const Icon(Icons.source_outlined), children: [for (final item in items) ListTile(dense: true, leading: Icon(item.verified ? Icons.verified_outlined : Icons.help_outline), title: Text(item.label), subtitle: Text('${item.source}${item.translation == null ? '' : ' - ${item.translation}'}'))]);
}

class _IncognitoNotice extends StatelessWidget {
  const _IncognitoNotice();

  @override
  Widget build(BuildContext context) => const Padding(padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4), child: Text('Incognito: conversation and research records will not be persisted.'));
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => MaterialBanner(content: Text(message), leading: const Icon(Icons.error_outline_rounded), actions: [TextButton(onPressed: onRetry, child: const Text('Retry'))]);
}

String _modeLabel(EdenAiMode mode) => switch (mode) {
  EdenAiMode.ask => 'Ask', EdenAiMode.study => 'Study', EdenAiMode.research => 'Research', EdenAiMode.compare => 'Compare', EdenAiMode.wordStudy => 'Word study', EdenAiMode.deepStudy => 'Deep study',
};
