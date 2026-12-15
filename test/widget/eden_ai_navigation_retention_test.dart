import 'package:eden_bible/app/navigation/eden_shell.dart';
import 'package:eden_bible/app/providers/notification_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('Eden AI chat stays mounted while visiting Settings',
      (tester) async {
    final router = GoRouter(
      initialLocation: '/eden-ai',
      routes: [
        ShellRoute(
          builder: (context, state, child) => EdenShell(child: child),
          routes: [
            GoRoute(
              path: '/eden-ai',
              builder: (_, __) => const _ChatDraftProbe(),
            ),
            GoRoute(
              path: '/settings',
              builder: (_, __) => const Scaffold(body: Text('Settings view')),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [unreadNotificationCountProvider.overrideWithValue(0)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('eden-ai-chat-draft')),
      'Continue this chat',
    );
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Settings view'), findsOneWidget);

    await tester.tap(find.text('Eden AI'));
    await tester.pumpAndSettle();

    expect(find.text('Settings view'), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('eden-ai-chat-draft')))
          .controller
          ?.text,
      'Continue this chat',
    );
  });
}

class _ChatDraftProbe extends StatefulWidget {
  const _ChatDraftProbe();

  @override
  State<_ChatDraftProbe> createState() => _ChatDraftProbeState();
}

class _ChatDraftProbeState extends State<_ChatDraftProbe> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: TextField(
          key: const ValueKey('eden-ai-chat-draft'),
          controller: _controller,
        ),
      );
}
