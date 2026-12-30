// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #687 / #702 — the workspace conversation THREAD, the one every surface
// opens. The list that once led to it is gone (#2383): discussions are
// listed in the Me messenger (`unified_inbox_test.dart`), and the thread's
// behaviour is driven in `messages_hub_test.dart` and
// `member_note_flow_test.dart`.
import 'dart:io';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/workspace/domain/conversation.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/member_note.dart';
import 'package:deskilo/features/workspace/providers/conversation_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/navigation.dart';

const _ana = Member(
  id: 'member-2',
  workspaceId: 'ws-1',
  userId: 'user-2',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
);

MemberNote _note(int n) => MemberNote(
      id: 'n-${n.toString().padLeft(4, '0')}',
      workspaceId: 'ws-1',
      fromMemberId: 'member-2',
      toMemberId: 'member-1',
      body: 'message $n',
      createdAt: DateTime.utc(2026, 7).add(Duration(minutes: n)),
      conversationId: 'conv-ana',
    );

/// #5153 -- the earlier pages fail while [failEarlier] says so.
class _Workspace extends FakeWorkspaceRepository {
  _Workspace() : super.withWorkspace();
  bool failEarlier = false;

  /// The sends that failed before reaching the server, while true.
  bool failSend = false;
  final List<String?> requestIds = [];

  @override
  Future<void> sendConversationMessage(String conversationId, String body, {String? requestId}) async {
    requestIds.add(requestId);
    if (failSend) throw StateError('answer lost');
    return super.sendConversationMessage(conversationId, body, requestId: requestId);
  }

  @override
  Future<List<MemberNote>> fetchConversationMessages(String conversationId,
      {int limit = 200, DateTime? before, String? beforeId}) async {
    if (before != null && failEarlier) throw StateError('earlier page unreachable');
    return super.fetchConversationMessages(conversationId, limit: limit, before: before, beforeId: beforeId);
  }
}

/// Ana's conversation holding [count] messages, opened as a page.
Future<_Workspace> _open(WidgetTester tester, int count) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final workspace = _Workspace()
    ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'}
    ..otherMembers.add(_ana)
    ..conversationMessages['conv-ana'] = [for (var n = 1; n <= count; n++) _note(n)]
    ..conversations.add(Conversation(
      id: 'conv-ana',
      kind: ConversationKind.direct,
      otherMemberId: 'member-2',
      lastAt: DateTime.utc(2026, 7),
    ));
  await tester.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: standardTestOverrides(workspace: workspace),
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  await openWorkspaceConversation(tester, 'conv-ana');
  return workspace;
}

/// A message from Ana lands in the open thread: the newest page is read again.
Future<void> _lands(WidgetTester tester, _Workspace workspace, int n) async {
  workspace.conversationMessages['conv-ana']!.add(_note(n));
  ProviderScope.containerOf(tester.element(find.byKey(const ValueKey('conversation-thread'))))
      .invalidate(conversationMessagesProvider('conv-ana'));
  await tester.pumpAndSettle();
}

Future<void> _scrollToTop(WidgetTester tester) async {
  await tester.dragUntilVisible(find.byKey(const ValueKey('conversation-load-earlier')),
      find.byKey(const ValueKey('conversation-thread')), const Offset(0, 600));
  await tester.pumpAndSettle();
}

void main() {
  group('the pieces the widget tree cannot show', () {
    test('ONE thread serves every surface (#702)', () {
      // There were two: this one, by conversation id, and an older sheet
      // that rebuilt a 1:1 thread by filtering every note the viewer
      // could see. They did not just look different — they marked READ
      // by different mechanisms, so a conversation read from a member's
      // profile stayed bold in the inbox with its badge intact.
      expect(
        File('lib/features/workspace/presentation/widgets/'
                'conversation_sheet.dart')
            .existsSync(),
        isFalse,
        reason: 'the second thread implementation is gone, not just unused',
      );
      final thread = File('lib/features/workspace/presentation/widgets/'
              'conversation_thread.dart')
          .readAsStringSync();
      expect(thread, contains('ConversationBubble('));
      // Every entry point that used to open the old sheet now resolves a
      // conversation id first.
      for (final path in const [
        'lib/features/members/presentation/screens/directory_screen.dart',
        'lib/features/events/presentation/widgets/note_row.dart',
        'lib/features/workspace/presentation/member_admin/member_action_look.dart',
        'lib/features/workspace/presentation/widgets/member_note_sheet.dart',
        'lib/features/reservations/presentation/widgets/message_reserver.dart',
      ]) {
        final source = File(path).readAsStringSync();
        expect(source, contains('openDirectConversation('), reason: path);
        expect(source, isNot(contains('showConversationSheet(')), reason: path);
      }
    });

    test('opening a conversation marks it read BEFORE the sheet shows', () {
      // So the badge and the row weight have settled by the time it
      // closes, rather than flickering on return.
      final source = File('lib/features/workspace/presentation/widgets/'
              'conversation_thread.dart')
          .readAsStringSync();
      final open = source.substring(source.indexOf('showConversationThread'));
      expect(open.indexOf('markConversationRead'),
          lessThan(open.indexOf('showAppSheet')));
    });
  });

  // #5153 -- the read mark follows the newest message, not the length of the page.
  testWidgets('at 200 messages, a new one on screen is marked read', (tester) async {
    final workspace = await _open(tester, 200);
    final opened = workspace.readConversations.length;
    await _lands(tester, workspace, 201);
    expect(find.text('message 201'), findsOneWidget);
    expect(workspace.readConversations.length, opened + 1, reason: 'the page is full: its length did not change');
  });

  testWidgets('the first message into an empty open thread is marked read', (tester) async {
    final workspace = await _open(tester, 0);
    final opened = workspace.readConversations.length;
    await _lands(tester, workspace, 1);
    expect(find.text('message 1'), findsOneWidget);
    expect(workspace.readConversations.length, opened + 1);
  });

  testWidgets('a failed "load earlier" is said with Try again, and what is shown stays', (tester) async {
    final workspace = await _open(tester, 250)..failEarlier = true;
    await _scrollToTop(tester);
    final scroll = tester.state<ScrollableState>(find.descendant(
        of: find.byKey(const ValueKey('conversation-thread')), matching: find.byType(Scrollable)).first);
    final at = scroll.position.pixels;
    await tester.tap(find.byKey(const ValueKey('conversation-load-earlier')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('conversation-earlier-failed')), findsOneWidget);
    expect(scroll.position.pixels, at, reason: 'the failure does not move the thread');
    expect(find.text('message 51'), findsOneWidget, reason: 'the oldest message shown is still there');

    workspace.failEarlier = false;
    await tester.tap(find.byKey(const ValueKey('conversation-earlier-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('conversation-earlier-failed')), findsNothing);
    await tester.dragUntilVisible(find.text('message 1'), find.byKey(const ValueKey('conversation-thread')),
        const Offset(0, 600));
    expect(find.text('message 1'), findsOneWidget, reason: 'Try again read the earlier page');
  });

  // #5153 -- a send repeated after a lost answer carries the same request id; a sent message frees it.
  testWidgets('a send that failed goes again with the same request id, the next message with its own', (tester) async {
    final workspace = await _open(tester, 1)..failSend = true;
    Future<void> send(String body) async {
      await tester.enterText(find.byKey(const ValueKey('member-note-body')), body);
      await tester.tap(find.byKey(const ValueKey('member-note-send')));
      await tester.pumpAndSettle();
    }

    await send('See you at nine');
    // The failure is said in a snack over the composer; it is put away before the second try.
    for (final m in tester.stateList<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))) {
      m.removeCurrentSnackBar();
    }
    await tester.pumpAndSettle();
    workspace.failSend = false;
    await send('See you at nine');
    await send('Bring the key');
    expect(workspace.requestIds, hasLength(3), reason: 'three sends reached the repository');
    final [first, again, next] = workspace.requestIds;
    expect(first, isNotNull);
    expect(again, first, reason: 'the same draft sent again is the same request');
    expect(next, isNot(first), reason: 'a sent message is done: the next one is another request');
    expect([for (final n in workspace.conversationMessages['conv-ana']!) n.body].where((b) => b == 'See you at nine'),
        hasLength(1));
  });
}
