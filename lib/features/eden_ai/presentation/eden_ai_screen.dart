import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/providers/authentication_providers.dart';
import '../../../app/providers/database_providers.dart';
import '../../../app/providers/eden_ai_providers.dart';
import '../../../core/constants/app_config.dart';
import '../../authentication/domain/authentication_state.dart';
import '../../bible/domain/bible_reference_parser.dart';
import '../../bible/presentation/bible_reference_navigation.dart';
import '../../settings/application/settings_controller.dart';
import '../../settings/domain/settings_state.dart';
import '../data/eden_ai_performance_trace.dart';
import '../domain/eden_ai_citation_display.dart';
import '../domain/eden_ai_diagram.dart';
import '../domain/eden_ai_models.dart';
import '../domain/eden_ai_sources.dart';
import 'eden_ai_account_menu.dart';
import 'eden_ai_markdown.dart';
import 'eden_ai_controller.dart';
import 'eden_ai_diagram_view.dart';
import 'eden_ai_export_dialogs.dart';
import 'eden_ai_history_sheet.dart';
import 'eden_ai_incognito_theme.dart';
import 'eden_ai_mode_controls.dart';

class EdenAiScreen extends ConsumerStatefulWidget {
  const EdenAiScreen({
    super.key,
    this.contextLabel,
    this.passageContext,
    this.passageTranslation,
    this.conversationId,
    this.autoThemeAnalysis = false,
  });

  final String? contextLabel;
  final String? passageContext;
  final String? passageTranslation;
  final String? conversationId;
  final bool autoThemeAnalysis;

  @override
  ConsumerState<EdenAiScreen> createState() => _EdenAiScreenState();
}

class _EdenAiScreenState extends ConsumerState<EdenAiScreen> {
  final _inputController = TextEditingController();
  final _inputFocusNode = FocusNode();
  final _editController = TextEditingController();
  final _editFocusNode = FocusNode();
  final _conversationScrollController = ScrollController();
  String? _editingQuestionId;
  bool _didInitialConversationScroll = false;
  int _citationNavigationGeneration = 0;
  bool _isLoggingOut = false;
  final Map<String, String> _feedbackRatings = {};

  EdenAiChatArguments get _arguments => EdenAiChatArguments(
        contextLabel: widget.contextLabel,
        passageContext: widget.passageContext,
        passageTranslation: widget.passageTranslation,
        conversationId: widget.conversationId,
        autoThemeAnalysis: widget.autoThemeAnalysis,
        userId: ref.read(authenticationStateProvider).user?.id,
      );

  @override
  void dispose() {
    _inputController.dispose();
    _inputFocusNode.dispose();
    _editController.dispose();
    _editFocusNode.dispose();
    _conversationScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authenticationStateProvider);
    if (authState.status != AuthenticationStatus.authenticated) {
      return _AuthenticationGate(state: authState);
    }
    if (!AppConfig.hasEdenGatewayConfig) {
      return _ConfigurationGate(
        email: authState.user?.email,
        isLoggingOut: _isLoggingOut,
        onLogOut: _logOut,
      );
    }
    final settings =
        ref.watch(settingsProvider).valueOrNull ?? const SettingsState();
    final translationPreference =
        ref.watch(edenAiTranslationPreferenceProvider);
    final arguments = _arguments;
    final chat = ref.watch(edenAiChatProvider(arguments));
    ref.listen<EdenAiChatState>(
      edenAiChatProvider(arguments),
      (previous, next) {
        if (previous == null || !identical(previous.messages, next.messages)) {
          _scrollConversationToBottom();
        }
        if (next.errorMessage != null &&
            previous?.errorMessage != next.errorMessage) {
          final messenger = ScaffoldMessenger.maybeOf(context);
          messenger
            ?..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(next.errorMessage!),
                behavior: SnackBarBehavior.floating,
                duration: const Duration(seconds: 3),
              ),
            );
        }
      },
    );
    if (chat.messages.isNotEmpty && !_didInitialConversationScroll) {
      _didInitialConversationScroll = true;
      _scrollConversationToBottom();
    }
    final controller = ref.read(edenAiChatProvider(arguments).notifier);
    ref.listen<AsyncValue<String?>>(
      edenAiTranslationPreferenceProvider,
      (previous, next) {
        if (next.hasValue) controller.setTranslation(next.value);
      },
    );
    if (translationPreference.hasValue &&
        chat.translation != translationPreference.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        controller.setTranslation(translationPreference.value);
        controller.startAutoThemeAnalysis();
      });
    } else if (translationPreference.hasValue && widget.autoThemeAnalysis) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) controller.startAutoThemeAnalysis();
      });
    }
    final theme = chat.isIncognito
        ? edenAiIncognitoTheme(dark: chat.incognitoDarkBackground)
        : Theme.of(context);
    return Theme(
      data: theme,
      child: Scaffold(
        appBar: AppBar(
          title: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Eden AI', style: TextStyle(fontWeight: FontWeight.w800)),
                Text('Bible Research Assistant',
                    style:
                        TextStyle(fontSize: 12, fontWeight: FontWeight.normal)),
              ]),
          actions: [
            IconButton(
                tooltip: 'Conversation history',
                onPressed: _showHistory,
                icon: const Icon(Icons.history_rounded)),
            EdenAiAccountMenu(
              email: authState.user?.email ?? 'Eden user',
              isIncognito: chat.isIncognito,
              incognitoDarkBackground: chat.incognitoDarkBackground,
              enabled: !_isLoggingOut,
              onSelected: (value) {
                if (value == 'incognito') {
                  controller.setIncognito(!chat.isIncognito);
                } else if (value == 'incognito_black') {
                  controller.setIncognitoDarkBackground(true);
                } else if (value == 'incognito_white') {
                  controller.setIncognitoDarkBackground(false);
                } else if (value == 'translation') {
                  unawaited(
                      _showTranslationPicker(controller, chat.translation));
                } else if (value == 'study_context') {
                  unawaited(_showStudyContext(chat, controller));
                } else if (value == 'log_out') {
                  unawaited(_logOut(controller));
                }
              },
            ),
            IconButton(
                tooltip: 'New chat',
                onPressed: chat.isLoading
                    ? null
                    : () {
                        controller.startNewChat();
                        _inputController.clear();
                        context.go('/eden-ai');
                      },
                icon: const Icon(Icons.add_rounded))
          ],
        ),
        body: Column(children: [
          if (chat.isPreparingContext) const LinearProgressIndicator(),
          EdenAiModeControls(
            mode: chat.mode,
            enabled: !chat.isLoading && !chat.isPreparingContext,
            onModeChanged: controller.setMode,
          ),
          if (chat.isIncognito) const _IncognitoNotice(),
          if (chat.hasMemory) const _MemoryNotice(),
          Expanded(
              child: _ConversationList(
                  state: chat,
                  fontSize: settings.readerFontSize,
                  scrollController: _conversationScrollController,
                  onCitationTap: _openCitation,
                  onRetry: _retry,
                  editingMessageId: _editingQuestionId,
                  editController: _editController,
                  editFocusNode: _editFocusNode,
                  onEdit: _startEditingQuestion,
                  onEditSubmit: _submitEditedQuestion,
                  onEditCancel: _cancelEditingQuestion,
                  feedbackRatings: _feedbackRatings,
                  onFeedback: _recordFeedback,
                  onShare: _shareResponse,
                  onCopy: _copyMessage,
                  onCreateDocument: _createDocument,
                  onOpenDiagram: _openDiagram,
                  onStartNewWithMemory: (message) {
                    if (controller.startNewChatWithMemory(message.id)) {
                      _inputController.clear();
                      _inputFocusNode.requestFocus();
                    }
                  })),
          _Composer(
              controller: _inputController,
              focusNode: _inputFocusNode,
              mode: chat.mode,
              enabled: !chat.isLoading && !chat.isPreparingContext,
              isLoading: chat.isLoading,
              onCancel: controller.cancelGeneration,
              onSubmit: _submit),
        ]),
      ),
    );
  }

  Future<void> _logOut([EdenAiChatController? controller]) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out of Eden AI?'),
        content: const Text(
          'Your conversations remain saved to your account. Another user can now log in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isLoggingOut = true);
    try {
      controller?.cancelGeneration();
      await ref.read(authenticationStateProvider.notifier).signOut();
      _inputController.clear();
    } catch (error, stackTrace) {
      developer.log(
        'Could not log out from Eden AI',
        name: 'eden.ai',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to log out. Please try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoggingOut = false);
    }
  }

  Future<void> _submit() async {
    final enteredPrompt = _inputController.text.trim();
    if (enteredPrompt.isEmpty) return;
    _inputController.clear();
    await ref.read(edenAiChatProvider(_arguments).notifier).submit(
          enteredPrompt,
          diagramRequest: _isBibleDiagramRequest(enteredPrompt),
        );
    if (!mounted) return;
    _inputFocusNode.requestFocus();
  }

  bool _isBibleDiagramRequest(String question) {
    if (!RegExp(
      r'\b(diagram|draw|sketch|schematic|blueprint|map|layout)\b',
      caseSensitive: false,
    ).hasMatch(question)) {
      return false;
    }
    return BibleReferenceParser.extractReferenceTexts(question).isNotEmpty ||
        RegExp(
          r'\b(bible|biblical|scripture|kjv|ark|tabernacle|temple|jerusalem|'
          r'eden|canaan|jericho|noah|moses|solomon|sinai|ararat|'
          r'promised land|holy place|holy of holies|altar|zion|babylon|'
          r'bethlehem|nazareth|jordan|dead sea|israel|judah)\b',
          caseSensitive: false,
        ).hasMatch(question);
  }

  void _startEditingQuestion(EdenAiChatMessage message) {
    setState(() {
      _editingQuestionId = message.id;
      _editController.text = message.text;
      _editController.selection = TextSelection.collapsed(
        offset: _editController.text.length,
      );
    });
    _editFocusNode.requestFocus();
  }

  void _submitEditedQuestion() {
    final messageId = _editingQuestionId;
    final prompt = _editController.text.trim();
    if (messageId == null || prompt.isEmpty) return;

    final controller = ref.read(edenAiChatProvider(_arguments).notifier);
    if (!controller.editQuestion(messageId, prompt)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This question cannot be edited right now.'),
        ),
      );
      return;
    }

    setState(() {
      _editingQuestionId = null;
      _editController.clear();
    });
    _editFocusNode.unfocus();
  }

  void _cancelEditingQuestion() {
    setState(() {
      _editingQuestionId = null;
      _editController.clear();
    });
    _editFocusNode.unfocus();
  }

  void _scrollConversationToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_conversationScrollController.hasClients) return;
      final position = _conversationScrollController.position;
      if (!position.hasContentDimensions) return;
      final bottom = position.maxScrollExtent;
      if (bottom > position.pixels) {
        _conversationScrollController.jumpTo(bottom);
      }
    });
  }

  Future<void> _showStudyContext(
    EdenAiChatState state,
    EdenAiChatController controller,
  ) =>
      showDialog<void>(
        context: context,
        builder: (_) => _StudyContextDialog(
          state: state,
          onChanged: controller.setStudyContext,
        ),
      );

  Future<void> _showTranslationPicker(
    EdenAiChatController controller,
    String? selectedTranslation,
  ) async {
    try {
      final translations = await ref.read(edenAiTranslationsProvider.future);
      if (!mounted) return;
      if (translations.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('No Bible translations are available in this database.'),
          ),
        );
        return;
      }

      final selected = await showDialog<String>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Choose a Bible translation'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext, ''),
              child: Row(
                children: [
                  Icon(selectedTranslation == null
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked),
                  const SizedBox(width: 12),
                  const Text('No selected translation'),
                ],
              ),
            ),
            for (final translation in translations)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, translation),
                child: Row(
                  children: [
                    Icon(selectedTranslation == translation
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked),
                    const SizedBox(width: 12),
                    Text(translation),
                  ],
                ),
              ),
          ],
        ),
      );
      if (selected == null || !mounted) return;
      final translation = selected.isEmpty ? null : selected;
      final preferences = ref.read(edenAiPreferencesProvider);
      if (translation == null) {
        await preferences.clearTranslation();
      } else {
        await preferences.setTranslation(translation);
      }
      controller.setTranslation(translation);
      ref.invalidate(edenAiTranslationPreferenceProvider);
    } catch (error, stackTrace) {
      developer.log(
        'Could not load or save the Eden AI Bible translation.',
        name: 'eden.ai.translation',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Bible translation could not be changed. Please try again.'),
          ),
        );
      }
    }
  }

  Future<void> _retry() async {
    _inputController.clear();
    await ref.read(edenAiChatProvider(_arguments).notifier).retryLast();
    if (!mounted) return;
    _inputFocusNode.requestFocus();
  }

  Future<void> _recordFeedback(
    EdenAiChatMessage message,
    String rating,
  ) async {
    final userId = ref.read(authenticationStateProvider).user?.id;
    if (userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign in again before sending answer feedback.'),
        ),
      );
      return;
    }

    String? details;
    if (rating == 'negative') {
      details = await showDialog<String>(
        context: context,
        builder: (_) => const _FeedbackDetailsDialog(),
      );
      if (details == null || !mounted) return;
    }

    try {
      final conversationId =
          ref.read(edenAiChatProvider(_arguments)).conversationId;
      await ref.read(edenAiFeedbackRepositoryProvider).saveAnswerFeedback(
            userId: userId,
            messageId: message.id,
            rating: rating,
            conversationId: conversationId,
            details: details,
          );
      if (!mounted) return;
      setState(() => _feedbackRatings[message.id] = rating);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thanks for your feedback.')),
      );
    } catch (error, stackTrace) {
      developer.log(
        'Could not save Eden AI answer feedback',
        name: 'eden.ai.feedback',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Feedback could not be saved. Please try again.'),
          ),
        );
      }
    }
  }

  Future<void> _shareResponse(EdenAiChatMessage message) async {
    try {
      await Share.share(
        message.text,
        subject: 'Eden AI response',
      );
    } catch (error, stackTrace) {
      developer.log(
        'Could not share Eden AI response',
        name: 'eden.ai.share',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The response could not be shared.')),
        );
      }
    }
  }

  Future<void> _createDocument(EdenAiChatMessage message) async {
    await showDialog<void>(
      context: context,
      builder: (_) => EdenAiDocumentDialog(content: message.text),
    );
  }

  Future<void> _openDiagram(EdenAiChatMessage message) async {
    final spec = EdenAiDiagramSpec.tryParse(
      message.text,
      context: message.supportingContext,
    );
    if (spec == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'A verified diagram could not be made from the available KJV '
            'passages. Try asking with a specific Bible reference.',
          ),
        ),
      );
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (_) => EdenAiDiagramDialog(
        spec: spec,
        sources: message.supportingContext,
      ),
    );
  }

  Future<void> _copyMessage(EdenAiChatMessage message) async {
    try {
      await Clipboard.setData(ClipboardData(text: message.text));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.fromLTRB(16, 0, 16, 96),
            content: Text('Copied to clipboard.'),
          ),
        );
      }
    } catch (error, stackTrace) {
      developer.log(
        'Could not copy Eden AI message',
        name: 'eden.ai.clipboard',
        error: error,
        stackTrace: stackTrace,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            margin: EdgeInsets.fromLTRB(16, 0, 16, 96),
            content: Text('The message could not be copied.'),
          ),
        );
      }
    }
  }

  Future<void> _openCitation(EdenAiCitation citation) async {
    final requestGeneration = ++_citationNavigationGeneration;
    try {
      final repository = ref.read(bibleRepositoryProvider);
      final locations = await repository.availableLocations();
      if (!mounted || requestGeneration != _citationNavigationGeneration) {
        return;
      }
      final reference =
          BibleReferenceParser(locations).parse(citation.reference);
      if (reference?.startVerse == null) {
        _showCitationError(
          'This Scripture reference could not be matched to a verse in the requested Bible translation.',
          requestGeneration,
        );
        return;
      }
      final chapter = await repository.loadChapter(
        book: reference!.book,
        chapter: reference.chapter,
        translation: citation.translation,
      );
      if (!mounted || requestGeneration != _citationNavigationGeneration) {
        return;
      }
      final verseNumbers = chapter.map((verse) => verse.verse).toSet();
      final startVerse = reference.startVerse!;
      final endVerse = reference.endVerse ?? startVerse;
      if (endVerse - startVerse + 1 > verseNumbers.length ||
          List<int>.generate(endVerse - startVerse + 1, (index) {
            return startVerse + index;
          }).any((verse) => !verseNumbers.contains(verse))) {
        _showCitationError(
          'This Scripture passage is not available in the requested Bible translation.',
          requestGeneration,
        );
        return;
      }
      openBibleReference(
        context,
        book: reference.book,
        chapter: reference.chapter,
        verse: startVerse,
        endVerse: endVerse == startVerse ? null : endVerse,
        translation: citation.translation,
      );
    } on Exception catch (error, stackTrace) {
      developer.log(
        'Could not resolve an Eden AI Scripture reference.',
        name: 'eden.bible.navigation',
        error: error,
        stackTrace: stackTrace,
      );
      _showCitationError(
        'The Bible passage could not be loaded. Please try again.',
        requestGeneration,
      );
    }
  }

  void _showCitationError(String message, int requestGeneration) {
    if (!mounted || requestGeneration != _citationNavigationGeneration) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _showHistory() async {
    final repository = ref.read(edenAiConversationRepositoryProvider);
    await showEdenAiHistory(
      context: context,
      repository: repository,
      onOpen: (conversation) {
        context.go(Uri(
          path: '/eden-ai',
          queryParameters: {'conversation': conversation.id},
        ).toString());
      },
    );
  }
}

class _AuthenticationGate extends StatelessWidget {
  const _AuthenticationGate({required this.state});

  final AuthenticationState state;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 400;
    return Scaffold(
      appBar: AppBar(title: const Text('Eden AI')),
      body: ListView(
        padding: EdgeInsets.all(compact ? 16 : 24),
        children: [
          Text(
            'Eden AI requires an account',
            style: TextStyle(
              fontSize: compact ? 18 : 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Log in to use the secure AI gateway and keep your study conversations connected to your account.',
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => context.push('/auth/register'),
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const Text('Create an Eden account'),
          ),
          OutlinedButton.icon(
            onPressed: () => context.push('/auth/login'),
            icon: const Icon(Icons.login_rounded),
            label: const Text('Log in'),
          ),
          if (state.message != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                state.message!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }
}

class _ConfigurationGate extends StatelessWidget {
  const _ConfigurationGate({
    required this.email,
    required this.isLoggingOut,
    required this.onLogOut,
  });

  final String? email;
  final bool isLoggingOut;
  final VoidCallback onLogOut;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Eden AI')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'The Eden AI gateway is not configured for this build.',
                  textAlign: TextAlign.center,
                ),
                if (email != null) ...[
                  const SizedBox(height: 12),
                  Text('Logged in as $email'),
                ],
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: isLoggingOut ? null : onLogOut,
                  icon: isLoggingOut
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.logout_rounded),
                  label: Text(isLoggingOut ? 'Logging out...' : 'Log out'),
                ),
              ],
            ),
          ),
        ),
      );
}

class _MemoryNotice extends StatelessWidget {
  const _MemoryNotice();

  @override
  Widget build(BuildContext context) => Container(
        key: const ValueKey('edenAiMemoryNotice'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        color: Theme.of(context).colorScheme.secondaryContainer,
        child: Text(
          'Memory is on: Eden AI will use the previous conversation as context for your questions.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
}

class _FeedbackDetailsDialog extends StatefulWidget {
  const _FeedbackDetailsDialog();

  @override
  State<_FeedbackDetailsDialog> createState() => _FeedbackDetailsDialogState();
}

class _FeedbackDetailsDialogState extends State<_FeedbackDetailsDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('What could be improved?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Your rating and optional comments will be shared with Eden to help improve answers.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              autofocus: true,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'Add details (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, _controller.text.trim()),
            child: const Text('Send feedback'),
          ),
        ],
      );
}

class _ConversationList extends StatelessWidget {
  const _ConversationList(
      {required this.state,
      required this.fontSize,
      required this.scrollController,
      required this.onCitationTap,
      required this.onRetry,
      required this.editingMessageId,
      required this.editController,
      required this.editFocusNode,
      required this.onEdit,
      required this.onEditSubmit,
      required this.onEditCancel,
      required this.feedbackRatings,
      required this.onFeedback,
      required this.onShare,
      required this.onCopy,
      required this.onCreateDocument,
      required this.onOpenDiagram,
      required this.onStartNewWithMemory});

  final EdenAiChatState state;
  final double fontSize;
  final ScrollController scrollController;
  final ValueChanged<EdenAiCitation> onCitationTap;
  final VoidCallback onRetry;
  final String? editingMessageId;
  final TextEditingController editController;
  final FocusNode editFocusNode;
  final ValueChanged<EdenAiChatMessage> onEdit;
  final VoidCallback onEditSubmit;
  final VoidCallback onEditCancel;
  final Map<String, String> feedbackRatings;
  final void Function(EdenAiChatMessage message, String rating) onFeedback;
  final ValueChanged<EdenAiChatMessage> onShare;
  final ValueChanged<EdenAiChatMessage> onCopy;
  final ValueChanged<EdenAiChatMessage> onCreateDocument;
  final ValueChanged<EdenAiChatMessage> onOpenDiagram;
  final ValueChanged<EdenAiChatMessage> onStartNewWithMemory;

  @override
  Widget build(BuildContext context) {
    if (state.messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Text(
            'Ask a question about Scripture to begin.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final activeAssistant = state.messages.lastWhere(
      (message) => !message.fromUser,
      orElse: () => state.messages.last,
    );
    final activeMode = activeAssistant.requestMode ?? state.mode;
    final showProgress = state.isLoading && activeMode != EdenAiMode.ask;
    return ListView.builder(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
        itemCount: state.messages.length + (showProgress ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == state.messages.length) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Row(
                children: [
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _studyResearchProgressLabel(state),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                ],
              ),
            );
          }
          final message = state.messages[index];
          final diagramSpec = message.diagramRequest
              ? EdenAiDiagramSpec.tryParse(
                  message.text,
                  context: message.supportingContext,
                )
              : null;
          return _MessageBubble(
              key: ValueKey(message.id),
              message: message,
              fontSize: fontSize,
              citations: message.citations,
              onCitationTap: onCitationTap,
              isEditing: editingMessageId == message.id,
              canEdit: !state.isLoading &&
                  (state.isIncognito ||
                      (state.conversationId != null &&
                          message.sequenceNumber != null &&
                          index + 1 < state.messages.length &&
                          state.messages[index + 1].sequenceNumber ==
                              message.sequenceNumber! + 1)) &&
                  index + 1 < state.messages.length &&
                  !state.messages[index + 1].fromUser &&
                  state.messages[index + 1].status ==
                      EdenAiMessageStatus.complete &&
                  state.messages[index + 1].persistenceWarning == null,
              editController: editController,
              editFocusNode: editFocusNode,
              onEdit: () => onEdit(message),
              onEditSubmit: onEditSubmit,
              onEditCancel: onEditCancel,
              feedbackRating: feedbackRatings[message.id],
              onFeedback: (rating) => onFeedback(message, rating),
              onShare: () => onShare(message),
              onCopy: () => onCopy(message),
              onCreateDocument: () => onCreateDocument(message),
              onOpenDiagram: () => onOpenDiagram(message),
              diagramSpec: diagramSpec,
              onStartNewWithMemory: () => onStartNewWithMemory(message),
              onRetry: message.status == EdenAiMessageStatus.failed ||
                      message.status == EdenAiMessageStatus.incomplete ||
                      message.status == EdenAiMessageStatus.partial ||
                      message.status == EdenAiMessageStatus.fallback
                  ? onRetry
                  : null);
        });
  }
}

String _studyResearchProgressLabel(EdenAiChatState state) {
  final step =
      state.researchTrail.isEmpty ? '' : state.researchTrail.last.toLowerCase();
  if (step.startsWith('task_planning')) {
    return 'Understanding your question...';
  }
  if (step.startsWith('research_action') ||
      step.startsWith('review_gap_retrieval') ||
      step.startsWith('external_source')) {
    return 'Gathering relevant material...';
  }
  if (step.startsWith('generation_started')) {
    return 'Drafting an answer...';
  }
  if (step.startsWith('answer_review')) {
    return 'Checking the answer before finalizing...';
  }
  if (step.startsWith('answer_correction')) {
    return 'Improving the draft...';
  }
  if (state.isPreparingContext ||
      step.startsWith('request_started') ||
      step.startsWith('context_processed')) {
    return 'Preparing relevant context...';
  }
  return 'Working on your answer...';
}

class _MessageBubble extends StatefulWidget {
  const _MessageBubble(
      {super.key,
      required this.message,
      required this.fontSize,
      required this.citations,
      required this.onCitationTap,
      required this.isEditing,
      required this.canEdit,
      required this.editController,
      required this.editFocusNode,
      required this.onEdit,
      required this.onEditSubmit,
      required this.onEditCancel,
      required this.feedbackRating,
      required this.onFeedback,
      required this.onShare,
      required this.onCopy,
      required this.onCreateDocument,
      required this.onOpenDiagram,
      required this.diagramSpec,
      required this.onStartNewWithMemory,
      this.onRetry});

  final EdenAiChatMessage message;
  final double fontSize;
  final List<EdenAiCitation> citations;
  final ValueChanged<EdenAiCitation> onCitationTap;
  final bool isEditing;
  final bool canEdit;
  final TextEditingController editController;
  final FocusNode editFocusNode;
  final VoidCallback onEdit;
  final VoidCallback onEditSubmit;
  final VoidCallback onEditCancel;
  final String? feedbackRating;
  final ValueChanged<String> onFeedback;
  final VoidCallback onShare;
  final VoidCallback onCopy;
  final VoidCallback onCreateDocument;
  final VoidCallback onOpenDiagram;
  final EdenAiDiagramSpec? diagramSpec;
  final VoidCallback onStartNewWithMemory;
  final VoidCallback? onRetry;

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble> {
  bool _reportedFirstRenderedFrame = false;

  @override
  void initState() {
    super.initState();
    _scheduleFirstRenderedFrame();
  }

  @override
  void didUpdateWidget(covariant _MessageBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.text != widget.message.text ||
        oldWidget.message.performanceTrace != widget.message.performanceTrace) {
      _scheduleFirstRenderedFrame();
    }
  }

  void _scheduleFirstRenderedFrame() {
    final message = widget.message;
    final trace = message.performanceTrace;
    if (_reportedFirstRenderedFrame ||
        message.fromUser ||
        !EdenAiPerformanceTrace.hasMeaningfulAnswerText(message.text) ||
        trace == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final renderObject = context.findRenderObject();
      if (renderObject is! RenderBox || !renderObject.hasSize) return;
      _reportedFirstRenderedFrame = true;
      trace.record(
        'first_rendered_answer_frame',
        durationMs: trace.elapsedMs,
        once: true,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final citations = widget.citations;
    final fontSize = widget.fontSize;
    final isEditing = widget.isEditing;
    final canEdit = widget.canEdit;
    final editController = widget.editController;
    final editFocusNode = widget.editFocusNode;
    final onEdit = widget.onEdit;
    final onEditSubmit = widget.onEditSubmit;
    final onEditCancel = widget.onEditCancel;
    final feedbackRating = widget.feedbackRating;
    final onFeedback = widget.onFeedback;
    final onShare = widget.onShare;
    final onCopy = widget.onCopy;
    final onCreateDocument = widget.onCreateDocument;
    final onOpenDiagram = widget.onOpenDiagram;
    final diagramSpec = widget.diagramSpec;
    final onStartNewWithMemory = widget.onStartNewWithMemory;
    final onRetry = widget.onRetry;
    final visibleCitations = const EdenAiCitationDisplay().select(citations);
    final colorScheme = Theme.of(context).colorScheme;
    final contentStyle =
        (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
      fontSize: fontSize,
      color: message.fromUser ? colorScheme.onPrimaryContainer : null,
    );
    final color = message.fromUser
        ? colorScheme.primaryContainer
        : colorScheme.surfaceContainerHighest;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final maxBubbleWidth = screenWidth < 667 ? screenWidth * 0.84 : 560.0;
    final compact = screenWidth < 400;
    final bubblePadding = message.fromUser
        ? 4.0
        : compact
            ? 4.0
            : 8.0;
    final labelSpacing = message.fromUser
        ? 1.0
        : compact
            ? 2.0
            : 4.0;
    final bubbleCard = Card(
        margin: EdgeInsets.symmetric(vertical: compact ? 2 : 3),
        color: color,
        child: Padding(
            padding: EdgeInsets.all(bubblePadding),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message.fromUser ? 'You' : 'Eden AI',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: message.fromUser
                                ? colorScheme.onPrimaryContainer
                                : null,
                          )),
                  SizedBox(height: labelSpacing),
                  if (!message.fromUser &&
                      message.isProvisional &&
                      message.status == EdenAiMessageStatus.streaming)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        'This response is still being prepared.',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ),
                  if (message.text.isEmpty &&
                      message.status == EdenAiMessageStatus.streaming)
                    const LinearProgressIndicator()
                  else if (message.fromUser && isEditing)
                    TextField(
                      controller: editController,
                      focusNode: editFocusNode,
                      style: contentStyle,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => onEditSubmit(),
                      decoration: InputDecoration(
                        hintText: 'Edit your question',
                        suffixIcon: IconButton(
                          tooltip: 'Send edited question',
                          onPressed: onEditSubmit,
                          icon: const Icon(Icons.send_rounded),
                        ),
                      ),
                    )
                  else if (message.fromUser)
                    SelectableText(message.text, style: contentStyle)
                  else if (message.diagramRequest && diagramSpec != null)
                    EdenAiDiagramCard(
                      spec: diagramSpec,
                      onOpen: onOpenDiagram,
                    )
                  else if (message.diagramRequest &&
                      message.status == EdenAiMessageStatus.complete)
                    const Text(
                      'A diagram could not be verified from the '
                      'available local KJV text. Try again with a '
                      'specific passage reference.',
                    )
                  else if (message.diagramRequest)
                    const LinearProgressIndicator()
                  else
                    SelectableText.rich(
                        edenAiMarkdownText(message.text, contentStyle)),
                  if (!message.fromUser && message.persistenceWarning != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        message.persistenceWarning!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colorScheme.error,
                            ),
                      ),
                    ),
                  if (message.fromUser && isEditing)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: onEditCancel,
                        icon: const Icon(Icons.close_rounded),
                        label: const Text('Cancel'),
                      ),
                    ),
                  if (message.fromUser && !isEditing)
                    Wrap(
                      spacing: 0,
                      children: [
                        IconButton(
                          tooltip: 'Edit question',
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.only(top: 4),
                          alignment: Alignment.topCenter,
                          constraints: const BoxConstraints.tightFor(
                            width: 40,
                            height: 40,
                          ),
                          color: colorScheme.onPrimaryContainer,
                          onPressed: canEdit ? onEdit : null,
                          icon: const Icon(Icons.edit_outlined, size: 18),
                        ),
                        IconButton(
                          tooltip: 'Copy question',
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.only(top: 4),
                          alignment: Alignment.topCenter,
                          constraints: const BoxConstraints.tightFor(
                            width: 40,
                            height: 40,
                          ),
                          color: colorScheme.onPrimaryContainer,
                          onPressed: onCopy,
                          icon: const Icon(Icons.copy_rounded, size: 18),
                        ),
                      ],
                    ),
                  if (!message.fromUser && visibleCitations.isNotEmpty)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Scriptures to read',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 4),
                        _CitationRow(
                          citations: visibleCitations,
                          onTap: widget.onCitationTap,
                        ),
                      ],
                    ),
                  if (!message.fromUser &&
                      message.sourceBundle?.reviewStatus != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('Answer verification'),
                            content: Text(
                              _reviewStatusExplanation(
                                message.sourceBundle!.reviewStatus!,
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                                child: const Text('Close'),
                              ),
                            ],
                          ),
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _reviewStatusIcon(
                                  message.sourceBundle!.reviewStatus!,
                                ),
                                size: 16,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _reviewStatusLabel(
                                  message.sourceBundle!.reviewStatus!,
                                ),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (!message.fromUser &&
                      message.sourceBundle?.sources.isNotEmpty == true)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        Text(
                          'Research sources',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 4),
                        for (final source in message.sourceBundle!.sources)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                InkWell(
                                  onTap: () async {
                                    final uri = Uri.tryParse(source.url);
                                    if (uri == null) return;
                                    try {
                                      await launchUrl(
                                        uri,
                                        mode: LaunchMode.externalApplication,
                                      );
                                    } on Exception {
                                      if (!context.mounted) return;
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'This source link could not be opened.',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                  child: Text(
                                    '${source.id}: ${source.title}',
                                    style: contentStyle.copyWith(
                                      fontWeight: FontWeight.w700,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                                Text(
                                  [
                                    if (source.publisher != null)
                                      source.publisher!,
                                    source.sourceFormat == 'search_snippet'
                                        ? 'Search snippet'
                                        : source.sourceFormat == 'full_document'
                                            ? 'Full document'
                                            : source.sourceFormat ==
                                                    'partial_document'
                                                ? 'Partial document'
                                                : source.sourceFormat ==
                                                        'section'
                                                    ? 'Document section'
                                                    : source.sourceFormat ==
                                                            'inaccessible'
                                                        ? 'Inaccessible document'
                                                        : 'Source result',
                                    if (source.sourceCategory != null)
                                      'Candidate category: ${source.sourceCategory}',
                                  ].join(' · '),
                                  style: contentStyle.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  if (!message.fromUser &&
                      message.text.isNotEmpty &&
                      message.status == EdenAiMessageStatus.complete)
                    Wrap(
                      spacing: 0,
                      runSpacing: 0,
                      children: [
                        IconButton(
                          tooltip: 'Helpful',
                          visualDensity: VisualDensity.compact,
                          isSelected: feedbackRating == 'positive',
                          onPressed: () => onFeedback('positive'),
                          icon: const Icon(
                            Icons.thumb_up_alt_outlined,
                            size: 18,
                          ),
                          selectedIcon: const Icon(
                            Icons.thumb_up,
                            size: 18,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Not helpful',
                          visualDensity: VisualDensity.compact,
                          isSelected: feedbackRating == 'negative',
                          onPressed: () => onFeedback('negative'),
                          icon: const Icon(
                            Icons.thumb_down_alt_outlined,
                            size: 18,
                          ),
                          selectedIcon: const Icon(
                            Icons.thumb_down,
                            size: 18,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Share response',
                          visualDensity: VisualDensity.compact,
                          onPressed: onShare,
                          icon: const Icon(
                            Icons.share_outlined,
                            size: 18,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copy response',
                          visualDensity: VisualDensity.compact,
                          onPressed: onCopy,
                          icon: const Icon(
                            Icons.copy_rounded,
                            size: 18,
                          ),
                        ),
                        if (!message.diagramRequest)
                          IconButton(
                            tooltip: 'Preview or download as a document',
                            visualDensity: VisualDensity.compact,
                            onPressed: onCreateDocument,
                            icon: const Icon(
                              Icons.file_download_outlined,
                              size: 18,
                            ),
                          ),
                        IconButton(
                          tooltip: 'Start new with memory',
                          visualDensity: VisualDensity.compact,
                          onPressed: onStartNewWithMemory,
                          icon: const Icon(
                            Icons.forum_outlined,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                  if (message.status == EdenAiMessageStatus.failed ||
                      message.status == EdenAiMessageStatus.incomplete ||
                      message.status == EdenAiMessageStatus.partial ||
                      message.status == EdenAiMessageStatus.fallback ||
                      message.status == EdenAiMessageStatus.cancelled)
                    Row(children: [
                      Expanded(
                        child: Text(switch (message.status) {
                          EdenAiMessageStatus.incomplete =>
                            'This answer may be incomplete.',
                          EdenAiMessageStatus.partial =>
                            'This answer is partial and may be incomplete.',
                          EdenAiMessageStatus.fallback =>
                            'This limited fallback is not fully researched or reviewed.',
                          EdenAiMessageStatus.cancelled =>
                            'This response was stopped.',
                          _ => 'Could not complete this response.',
                        }),
                      ),
                      if (onRetry != null)
                        TextButton.icon(
                            onPressed: onRetry,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Retry'))
                    ]),
                ])));
    return Align(
        alignment:
            message.fromUser ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxBubbleWidth),
          child: message.fromUser
              ? Align(
                  widthFactor: 1,
                  alignment: Alignment.centerLeft,
                  child: bubbleCard,
                )
              : bubbleCard,
        ));
  }
}

class _CitationRow extends StatelessWidget {
  const _CitationRow({
    required this.citations,
    required this.onTap,
  });

  final List<EdenAiCitation> citations;
  final ValueChanged<EdenAiCitation> onTap;

  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Wrap(spacing: 6, runSpacing: 4, children: [
        for (final citation in citations)
          ActionChip(
              label: Text(const EdenAiCitationDisplay().label(citation)),
              avatar: const Icon(Icons.menu_book_rounded, size: 16),
              onPressed: () => onTap(citation))
      ]));
}

class _StudyContextDialog extends StatefulWidget {
  const _StudyContextDialog({
    required this.state,
    required this.onChanged,
  });

  final EdenAiChatState state;
  final void Function({bool? notes, bool? bookmarks, bool? highlights})
      onChanged;

  @override
  State<_StudyContextDialog> createState() => _StudyContextDialogState();
}

class _StudyContextDialogState extends State<_StudyContextDialog> {
  late bool _useNotes = widget.state.useNotes;
  late bool _useBookmarks = widget.state.useBookmarks;
  late bool _useHighlights = widget.state.useHighlights;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Study context'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Private material is sent only when enabled.',
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              value: _useNotes,
              onChanged: (value) {
                if (value == null) return;
                setState(() => _useNotes = value);
                widget.onChanged(notes: value);
              },
              title: const Text('Use my notes'),
              secondary: const Icon(Icons.notes_outlined),
              contentPadding: EdgeInsets.zero,
            ),
            CheckboxListTile(
              value: _useBookmarks,
              onChanged: (value) {
                if (value == null) return;
                setState(() => _useBookmarks = value);
                widget.onChanged(bookmarks: value);
              },
              title: const Text('Use my bookmarks'),
              secondary: const Icon(Icons.bookmark_outline_rounded),
              contentPadding: EdgeInsets.zero,
            ),
            CheckboxListTile(
              value: _useHighlights,
              onChanged: (value) {
                if (value == null) return;
                setState(() => _useHighlights = value);
                widget.onChanged(highlights: value);
              },
              title: const Text('Use my highlights'),
              secondary: const Icon(Icons.highlight_outlined),
              contentPadding: EdgeInsets.zero,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      );
}

class _Composer extends StatelessWidget {
  const _Composer(
      {required this.controller,
      required this.focusNode,
      required this.mode,
      required this.enabled,
      required this.isLoading,
      required this.onCancel,
      required this.onSubmit});

  final TextEditingController controller;
  final FocusNode focusNode;
  final EdenAiMode mode;
  final bool enabled;
  final bool isLoading;
  final VoidCallback onCancel;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) => Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 8,
      child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(
                child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    style: Theme.of(context).textTheme.bodyLarge,
                    enabled: enabled,
                    cursorColor: Theme.of(context).colorScheme.onSurface,
                    minLines: 1,
                    maxLines: 5,
                    maxLength: 12000,
                    decoration: InputDecoration(
                        hintText: _composerHint(mode),
                        labelText: 'Question',
                        border: const OutlineInputBorder(),
                        counterText: ''))),
            const SizedBox(width: 8),
            if (isLoading)
              IconButton.filled(
                  tooltip: 'Stop generating',
                  onPressed: onCancel,
                  icon: const Icon(Icons.stop_rounded))
            else
              ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (_, value, __) => Semantics(
                      label: 'Send question',
                      button: true,
                      child: IconButton.filled(
                          tooltip: 'Send question',
                          onPressed: enabled && value.text.trim().isNotEmpty
                              ? onSubmit
                              : null,
                          icon: const Icon(Icons.arrow_upward_rounded)))),
          ])));
}

class EdenAiContextStrip extends StatelessWidget {
  const EdenAiContextStrip({super.key, required this.items});

  final List<EdenAiContextItem> items;

  @override
  Widget build(BuildContext context) {
    final hasLocalScriptureMatch = items.any(_isLocalScriptureMatch);
    return ExpansionTile(
        title: Text('Sources (${items.length})'),
        leading: const Icon(Icons.source_outlined),
        children: [
          if (hasLocalScriptureMatch)
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'A local match confirms only that the text corresponds to '
                'Scripture stored in this device’s Bible database. It does '
                'not independently verify the Bible edition, upstream source '
                'archive, original-language accuracy, KJV alignment, or a '
                'research interpretation.',
              ),
            ),
          for (final item in items)
            ListTile(
                dense: true,
                leading: Icon(_isLocalScriptureMatch(item)
                    ? Icons.check_circle_outline
                    : Icons.help_outline),
                title: Text(item.label),
                subtitle: Text(_isLocalScriptureMatch(item)
                    ? 'Local text match · Matches the Scripture text stored '
                        'in this device’s Bible database.'
                    : '${item.source}${item.translation == null ? '' : ' - ${item.translation}'}'))
        ]);
  }

  bool _isLocalScriptureMatch(EdenAiContextItem item) =>
      item.sourceType == EdenAiSourceType.scripture &&
      item.verified &&
      item.source.startsWith('local Bible database');
}

class _IncognitoNotice extends StatelessWidget {
  const _IncognitoNotice();

  @override
  Widget build(BuildContext context) => const Padding(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Text(
          'Incognito: conversation and research records will not be persisted.'));
}

String _reviewStatusLabel(EdenAiAnswerReviewStatus status) => switch (status) {
      EdenAiAnswerReviewStatus.pass => 'Independent review passed',
      EdenAiAnswerReviewStatus.passWithLimitations =>
        'Reviewed with limitations',
      EdenAiAnswerReviewStatus.needsImprovement =>
        'Review found needed corrections',
      EdenAiAnswerReviewStatus.failed => 'Review not satisfied',
      EdenAiAnswerReviewStatus.unavailable => 'Independent review unavailable',
    };

IconData _reviewStatusIcon(EdenAiAnswerReviewStatus status) => switch (status) {
      EdenAiAnswerReviewStatus.pass => Icons.verified_rounded,
      EdenAiAnswerReviewStatus.passWithLimitations ||
      EdenAiAnswerReviewStatus.needsImprovement ||
      EdenAiAnswerReviewStatus.failed =>
        Icons.warning_amber_rounded,
      EdenAiAnswerReviewStatus.unavailable => Icons.info_outline_rounded,
    };

String _reviewStatusExplanation(EdenAiAnswerReviewStatus status) =>
    switch (status) {
      EdenAiAnswerReviewStatus.pass =>
        'The independent review process found the answer consistent with the supplied evidence.',
      EdenAiAnswerReviewStatus.passWithLimitations =>
        'The independent review process found limitations or claims that could not be fully verified.',
      EdenAiAnswerReviewStatus.needsImprovement =>
        'The independent review process identified deficiencies and a correction or revision was attempted.',
      EdenAiAnswerReviewStatus.failed =>
        'The independent review process did not accept the answer as fully supported.',
      EdenAiAnswerReviewStatus.unavailable =>
        'Independent review could not be completed. The answer remains subject to the supplied evidence and should be checked carefully.',
    };

String _composerHint(EdenAiMode mode) => switch (mode) {
      EdenAiMode.ask => 'Ask anything...',
      EdenAiMode.study => 'Enter a passage or study question...',
      EdenAiMode.research =>
        'Ask Eden AI to investigate a topic or compare evidence...',
      EdenAiMode.compare =>
        'Compare passages, people, events, teachings, or concepts...',
    };
