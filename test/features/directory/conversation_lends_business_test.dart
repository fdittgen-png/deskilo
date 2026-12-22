// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A conversation borrows the session's business while it is open: the
// business before comes back when it closes, and neither the saved default nor
// the device's memory ever names the borrowed one.
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/presentation/messenger/open_inbox_entry.dart';
import 'package:deskilo/features/workspace/domain/conversation.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// The session is in ws-1; the conversation conv-2 lives in ws-2.
FakeWorkspaceRepository _twoBusinesses() {
  final repo = FakeWorkspaceRepository.withWorkspace()
    ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'}
    ..conversations.add(
      Conversation(
        id: 'conv-2',
        kind: ConversationKind.direct,
        otherMemberId: 'member-2',
        lastBody: 'see you at ten',
        lastAt: DateTime.utc(2026, 7, 15, 10),
      ),
    );
  repo.workspaces.add(
    repo.workspaces.first.copyWith(id: 'ws-2', name: 'La Serre'),
  );
  return repo;
}

void main() {
  for (final (name, entry) in [
    (
      'a conversation of another business',
      InboxEntry(
        source: '',
        kind: MessageContextKind.space,
        contextId: 'conv-2',
        title: 'Ana',
        lastAt: DateTime.utc(2026, 7, 15, 10),
        workspaceId: 'ws-2',
      ),
    ),
    (
      'a person whose references speak about another business',
      InboxEntry(
        source: '',
        kind: MessageContextKind.account,
        contextId: 'c-ana',
        title: 'Ana',
        lastAt: DateTime.utc(2026, 7, 15, 10),
        peerId: 'ana',
      ),
    ),
  ]) {
    testWidgets('$name is open for this session only, then gives it back', (
      tester,
    ) async {
      final repo = _twoBusinesses();
      final memory = InMemoryActiveWorkspaceStore();
      final messenger = FakeMessengerRepository()
        ..shared['ana'] = [(id: 'ws-2', name: 'La Serre')];
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Consumer(
              builder: (context, ref, _) {
                ref
                  ..watch(currentWorkspaceProvider)
                  ..watch(activeWorkspaceIdProvider);
                return Scaffold(
                  body: TextButton(
                    key: const ValueKey('open'),
                    onPressed: () => openInboxEntry(context, ref, entry),
                    child: const SizedBox(width: 40, height: 40),
                  ),
                );
              },
            ),
          ),
          GoRoute(
            path: '/conversation/:conversationId',
            builder: (_, _) => const Scaffold(),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: standardTestOverrides(
            workspace: repo,
            messenger: messenger,
            activeWorkspace: memory,
          ),
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final opener = find.byKey(const ValueKey('open'));
      final container = ProviderScope.containerOf(tester.element(opener));
      String? active() => container.read(activeWorkspaceIdProvider).value;
      expect(active(), 'ws-1');

      await tester.tap(opener);
      await tester.pumpAndSettle();
      expect(active(), 'ws-2');
      expect(repo.serverDefaultWorkspaceId, 'ws-1');
      expect(memory.value, isNull);

      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(active(), 'ws-1');
      expect(repo.serverDefaultWorkspaceId, 'ws-1');
      expect(memory.value, isNull);
    });
  }
}
