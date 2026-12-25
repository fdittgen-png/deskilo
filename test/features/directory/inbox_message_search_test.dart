// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5153 (was #5159) -- the inbox's search reaches into the messages of the
// selected workspace: a word of an older message, not the last of its
// thread, finds it, a tap opens that conversation, a word found nowhere says
// so once, and a search that failed says so with Try again.
import 'package:deskilo/core/ui/app_durations.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/me/presentation/me_messages_tab.dart';
import 'package:deskilo/features/workspace/domain/member_note.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';

/// Searches older messages only while [fail] is false.
class _Workspace extends FakeWorkspaceRepository {
  _Workspace() : super.withWorkspace();
  bool fail = false;

  @override
  Future<List<MemberNote>> searchMessages(String workspaceId, String query) async {
    if (fail) throw StateError('search unreachable');
    return super.searchMessages(workspaceId, query);
  }
}

MemberNote _note(String id, String body, DateTime at) => MemberNote(
      id: id,
      workspaceId: 'ws-1',
      fromMemberId: 'm-2',
      toMemberId: null,
      body: body,
      createdAt: at,
      conversationId: 'c-space',
    );

/// [words] in the search field, read once the field has been still for the debounce.
Future<void> _type(WidgetTester tester, String words) async {
  await tester.enterText(find.byKey(const ValueKey('unified-inbox-search-field')), words);
  await tester.pump();
  await tester.pump(AppDurations.searchDebounce);
  await tester.pumpAndSettle();
}

Future<(FakeMessengerRepository, _Workspace)> _search(WidgetTester tester, String words, {Override? me}) async {
  final messenger = FakeMessengerRepository()
    ..inboxRows.add({
      'context_kind': MessageContextKind.space.wire,
      'context_id': 'c-space',
      'workspace_id': 'ws-1',
      'workspace_name': 'Pézenas',
      'title': 'Étage 2 group',
      'last_body': 'See you tomorrow',
      'last_at': '2026-07-15T09:00:00Z',
      'unread': 1,
    });
  final workspace = _Workspace()
    ..conversationMessages['c-space'] = [
      _note('n-old', 'The projector cable is in drawer three', DateTime.utc(2026, 7, 1, 9)),
      _note('n-last', 'See you tomorrow', DateTime.utc(2026, 7, 15, 9)),
    ];
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, _) => const Scaffold(body: MeMessagesTab())),
    GoRoute(path: '/conversation/:id', builder: (_, s) => Text('thread ${s.pathParameters['id']}')),
  ]);
  addTearDown(router.dispose);
  await tester.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [...standardTestOverrides(messenger: messenger, workspace: workspace), me ?? newMe()],
    child: MaterialApp.router(
      routerConfig: router,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('unified-inbox-search')));
  await tester.pumpAndSettle();
  await _type(tester, words);
  return (messenger, workspace);
}

void main() {
  testWidgets('a word of an older message finds it, and a tap opens its conversation beside the list', (tester) async {
    final (messenger, _) = await _search(tester, 'projector');
    final beside = find.byKey(const ValueKey('messenger-split'));
    expect(find.descendant(of: beside, matching: find.byKey(const ValueKey('messenger-choose'))), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('inbox-message-match-n-old')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: beside, matching: find.textContaining('The projector cable is in drawer three')), findsOneWidget,
        reason: 'the conversation it is in is opened');
    expect(messenger.reads, contains('c-space'));
  });

  testWidgets('in the old Me a tap on the message found opens its conversation on its own page', (tester) async {
    final (_, workspace) = await _search(tester, 'projector', me: oldMe());
    expect(find.byKey(const ValueKey('inbox-entry-c-space')), findsNothing,
        reason: 'no title, last message or space holds the word');
    expect(find.byKey(const ValueKey('inbox-message-match-n-old')), findsOneWidget);
    expect(find.byKey(const ValueKey('inbox-message-match-n-last')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('inbox-message-match-n-old')));
    await tester.pumpAndSettle();
    expect(find.text('thread c-space'), findsOneWidget, reason: 'the conversation it is in is opened');
    expect(workspace.readConversations, contains('c-space'));
  });

  testWidgets('a word found nowhere says so once', (tester) async {
    await _search(tester, 'zzz');
    expect(find.byKey(const ValueKey('inbox-message-matches-none')), findsOneWidget);
    expect(find.byKey(const ValueKey('unified-inbox-empty')), findsNothing);
  });

  testWidgets('a search that failed is said with Try again, and Try again finds the message', (tester) async {
    final (_, held) = await _search(tester, 'zzz');
    held.fail = true;
    await _type(tester, 'projector');
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(find.byKey(const ValueKey('inbox-message-matches-none')), findsNothing,
        reason: 'a search that failed is never "nothing found"');
    held.fail = false;
    await tester.tap(find.byKey(const ValueKey('inbox-message-matches-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('inbox-message-match-n-old')), findsOneWidget);
  });
}
