import 'package:flutter/material.dart';

import '../data/eden_ai_conversation_repository.dart';
import 'eden_ai_mode_controls.dart';

Future<void> showEdenAiHistory({
  required BuildContext context,
  required EdenAiConversationRepository repository,
  required ValueChanged<EdenConversation> onOpen,
}) async {
  Widget historySheet(BuildContext modalContext) => EdenAiHistorySheet(
        repository: repository,
        onOpen: (conversation) {
          Navigator.pop(modalContext);
          onOpen(conversation);
        },
      );

  if (MediaQuery.sizeOf(context).width >= 600) {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => FractionallySizedBox(
        heightFactor: 0.92,
        child: historySheet(sheetContext),
      ),
    );
    return;
  }

  await showGeneralDialog<void>(
    context: context,
    useRootNavigator: false,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 250),
    pageBuilder: (panelContext, _, __) => SafeArea(
      child: Align(
        alignment: Alignment.centerRight,
        child: FractionallySizedBox(
          widthFactor: 0.88,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Material(
              color: Theme.of(panelContext).colorScheme.surface,
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(20),
              ),
              clipBehavior: Clip.antiAlias,
              child: historySheet(panelContext),
            ),
          ),
        ),
      ),
    ),
    transitionBuilder: (_, animation, __, child) => SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(1, 0),
        end: Offset.zero,
      ).animate(
        CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        ),
      ),
      child: child,
    ),
  );
}

class EdenAiHistorySheet extends StatefulWidget {
  const EdenAiHistorySheet({
    required this.repository,
    required this.onOpen,
    super.key,
  });

  final EdenAiConversationRepository repository;
  final ValueChanged<EdenConversation> onOpen;

  @override
  State<EdenAiHistorySheet> createState() => _EdenAiHistorySheetState();
}

class _EdenAiHistorySheetState extends State<EdenAiHistorySheet> {
  EdenAiHistorySnapshot? _history;
  bool _loading = true;
  String? _loadError;
  String _filter = 'active';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    var cachedHistoryLoaded = false;
    try {
      final cachedHistory = await widget.repository.loadHistory(
        syncCloud: false,
      );
      if (!mounted) return;
      cachedHistoryLoaded = true;
      _updateHistory(cachedHistory, loading: true);

      await WidgetsBinding.instance.endOfFrame;
      final history = await widget.repository.loadHistory();
      if (!mounted) return;
      _updateHistory(history, loading: false);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = cachedHistoryLoaded
            ? 'Could not refresh chat history: $error'
            : 'Could not load chat history: $error';
      });
    }
  }

  void _updateHistory(
    EdenAiHistorySnapshot history, {
    required bool loading,
  }) {
    setState(() {
      _history = history;
      _loading = loading;
      if (_filter.startsWith('folder:') &&
          !history.folders.any((folder) => 'folder:${folder.id}' == _filter)) {
        _filter = 'active';
      }
    });
  }

  List<EdenConversation> _visibleConversations(
    List<EdenConversation> conversations,
  ) {
    return conversations.where((conversation) {
      switch (_filter) {
        case 'archived':
          return conversation.archivedAt != null;
        case 'unfiled':
          return conversation.archivedAt == null &&
              conversation.folderId == null;
        case 'active':
          return conversation.archivedAt == null;
        default:
          final folderId = _filter.substring('folder:'.length);
          return conversation.archivedAt == null &&
              conversation.folderId == folderId;
      }
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final history = _history;
    final conversations = history == null
        ? const <EdenConversation>[]
        : _visibleConversations(history.conversations);
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Chat history',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Create folder',
                    onPressed: _createFolder,
                    icon: const Icon(Icons.create_new_folder_outlined),
                  ),
                  IconButton(
                    tooltip: 'Refresh history',
                    onPressed: _loading ? null : _reload,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ),
            if (history?.syncPending == true ||
                history?.syncIssue != null ||
                (history != null && _loadError != null))
              MaterialBanner(
                content: Text(
                  _loadError ??
                      history?.syncIssue ??
                      'Some history changes are waiting to sync.',
                ),
                actions: [
                  TextButton(
                    onPressed: _loading ? null : _reload,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            if (history != null) ...[
              _buildFolderPicker(history.folders),
              _buildFilters(),
            ],
            Expanded(
              child: _loading && conversations.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : _loadError != null && history == null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(_loadError!),
                                const SizedBox(height: 12),
                                FilledButton(
                                  onPressed: _reload,
                                  child: const Text('Try again'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : conversations.isEmpty
                          ? Center(
                              child: Text(
                                _filter == 'archived'
                                    ? 'No archived chats.'
                                    : 'No chats in this view yet.',
                              ),
                            )
                          : ListView.builder(
                              itemCount: conversations.length,
                              itemBuilder: (context, index) =>
                                  _buildConversationTile(conversations[index]),
                            ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFolderPicker(List<EdenAiFolder> folders) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
          child: Row(
            children: [
              Text(
                'Folders',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ],
          ),
        ),
        if (folders.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Create a folder to organize saved chats.'),
            ),
          )
        else
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final folder in folders)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ChoiceChip(
                          label: Text(folder.name),
                          selected: _filter == 'folder:${folder.id}',
                          onSelected: (_) =>
                              setState(() => _filter = 'folder:${folder.id}'),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Folder options',
                          onSelected: (action) =>
                              _handleFolderAction(action, folder),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'rename',
                              child: Text('Rename folder'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete folder'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildFilters() {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _filterChip('Active chats', 'active'),
          _filterChip('Unfiled', 'unfiled'),
          _filterChip('Archived', 'archived'),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String value) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _filter == value,
          onSelected: (_) => setState(() => _filter = value),
        ),
      );

  Widget _buildConversationTile(EdenConversation conversation) {
    final date = MaterialLocalizations.of(context)
        .formatShortDate(conversation.updatedAt.toLocal());
    final folder = _history?.folders
        .where((folder) => folder.id == conversation.folderId)
        .firstOrNull;
    return ListTile(
      leading: Icon(
        conversation.archivedAt == null
            ? Icons.forum_outlined
            : Icons.archive_outlined,
      ),
      title: Text(
        conversation.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          edenAiModeLabel(conversation.mode),
          if (folder != null) folder.name,
          date,
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => widget.onOpen(conversation),
      trailing: PopupMenuButton<String>(
        tooltip: 'Chat options',
        onSelected: (action) => _handleConversationAction(action, conversation),
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'rename', child: Text('Rename')),
          const PopupMenuItem(value: 'move', child: Text('Move to folder')),
          if (conversation.folderId != null)
            const PopupMenuItem(
              value: 'unfile',
              child: Text('Remove from folder'),
            ),
          PopupMenuItem(
            value: conversation.archivedAt == null ? 'archive' : 'restore',
            child: Text(
              conversation.archivedAt == null ? 'Archive chat' : 'Restore chat',
            ),
          ),
          const PopupMenuDivider(),
          const PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      ),
    );
  }

  Future<void> _handleConversationAction(
    String action,
    EdenConversation conversation,
  ) async {
    switch (action) {
      case 'rename':
        final title = await _askForName(
          title: 'Rename chat',
          label: 'Chat name',
          initialValue: conversation.title,
        );
        if (title != null) {
          await _perform(() =>
              widget.repository.renameConversation(conversation.id, title));
        }
      case 'move':
        final folderId = await _chooseFolder();
        if (folderId != null) {
          await _perform(() => widget.repository.moveConversationToFolder(
                conversation.id,
                folderId.isEmpty ? null : folderId,
              ));
        }
      case 'unfile':
        await _perform(() =>
            widget.repository.moveConversationToFolder(conversation.id, null));
      case 'archive':
        await _perform(
            () => widget.repository.archiveConversation(conversation.id));
      case 'restore':
        await _perform(
            () => widget.repository.restoreConversation(conversation.id));
      case 'delete':
        if (await _confirm(
          title: 'Delete chat?',
          message: 'This permanently deletes the chat and its saved messages.',
        )) {
          await _perform(
              () => widget.repository.deleteConversation(conversation.id));
        }
    }
  }

  Future<void> _handleFolderAction(String action, EdenAiFolder folder) async {
    if (action == 'rename') {
      final name = await _askForName(
        title: 'Rename folder',
        label: 'Folder name',
        initialValue: folder.name,
      );
      if (name != null) {
        await _perform(() => widget.repository.renameFolder(folder.id, name));
      }
    } else if (action == 'delete' &&
        await _confirm(
          title: 'Delete folder?',
          message: 'Chats in this folder will be moved to Unfiled.',
        )) {
      await _perform(() => widget.repository.deleteFolder(folder.id));
    }
  }

  Future<void> _createFolder() async {
    final name = await _askForName(
      title: 'Create folder',
      label: 'Folder name',
    );
    if (name == null) return;
    try {
      await widget.repository.createFolder(name);
      await _reload();
    } catch (error) {
      _showError(error);
    }
  }

  Future<String?> _askForName({
    required String title,
    required String label,
    String? initialValue,
  }) async {
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => _HistoryNameDialog(
        title: title,
        label: label,
        initialValue: initialValue,
      ),
    );
    if (result == null || result.trim().isEmpty) return null;
    return result.trim();
  }

  Future<String?> _chooseFolder() => showDialog<String>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Move chat to'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, ''),
              child: const Text('Unfiled'),
            ),
            for (final folder in _history?.folders ?? const <EdenAiFolder>[])
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, folder.id),
                child: Text(folder.name),
              ),
          ],
        ),
      );

  Future<bool> _confirm({
    required String title,
    required String message,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Continue'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _perform(Future<void> Function() action) async {
    try {
      await action();
      await _reload();
    } catch (error) {
      _showError(error);
    }
  }

  void _showError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not update chat history: $error')),
    );
  }
}

class _HistoryNameDialog extends StatefulWidget {
  const _HistoryNameDialog({
    required this.title,
    required this.label,
    this.initialValue,
  });

  final String title;
  final String label;
  final String? initialValue;

  @override
  State<_HistoryNameDialog> createState() => _HistoryNameDialogState();
}

class _HistoryNameDialogState extends State<_HistoryNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _controller,
          autofocus: true,
          maxLength: 80,
          decoration: InputDecoration(labelText: widget.label),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      );
}
