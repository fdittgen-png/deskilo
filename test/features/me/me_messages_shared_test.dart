// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S6 -- Me › Messages: a conversation opens beside the list at 1440 and as its own page at 390; its header says
// which businesses we share, each a chip in its hue; reading it lowers the dock's unread count. A failed read of the
// shared businesses says so with Try again and never reads as "none". Every fake is set here.
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'me_app.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

const _phone = Size(390, 844);
const _desk = Size(1440, 900);

/// The messenger: one unread conversation with Ana, with whom I share two businesses.
class _Messenger extends FakeMessengerRepository {
  _Messenger() {
    inboxRows.add({
      'context_kind': 'account',
      'context_id': 'c-ana',
      'title': 'Ana',
      'peer_id': 'ana',
      'unread': 2,
      'last_at': '2026-07-15T08:00:00Z',
    });
    threads[FakeMessengerRepository.threadKey(
      MessageContextKind.account,
      'c-ana',
    )] = [
      ContextMessage(
        id: 'm-ana',
        kind: MessageKind.accountMessage,
        body: 'Are you in tomorrow?',
        mine: false,
        authorName: 'Ana',
        createdAt: DateTime.utc(2026, 7, 15, 7),
      ),
    ];
    shared['ana'] = [
      (id: 'ws-1', name: 'Atelier'),
      (id: 'ws-2', name: 'Pézenas'),
    ];
  }

  /// When set, the shared businesses cannot be read.
  Exception? sharedFailure;

  @override
  Future<List<({String id, String name})>> sharedWorkspaces(String user) async {
    if (sharedFailure case final failure?) throw failure;
    return super.sharedWorkspaces(user);
  }

  @override
  Future<void> markAccountConversationRead(String conversation) async {
    await super.markAccountConversationRead(conversation);
    for (final row in inboxRows) {
      if (row['context_id'] == conversation) row['unread'] = 0;
    }
  }
}

Future<void> _open(WidgetTester tester, _Messenger messenger, Size size) async {
  final router = await pumpMeApp(
    tester,
    workspace: FakeWorkspaceRepository(workspaces: []),
    messenger: messenger,
    size: size,
    extraOverrides: [personalShellEnabledProvider.overrideWithValue(true)],
  );
  await goTo(tester, router, '/me/messages');
  await tester.tap(_key('inbox-entry-c-ana'));
  await tester.pumpAndSettle();
}

bool _dockSays(String count) => find
    .descendant(of: _key('me-tab-messages'), matching: find.text(count))
    .evaluate()
    .isNotEmpty;

void main() {
  for (final (name, size, split) in [
    ('a desk (1440)', _desk, true),
    ('a phone (390)', _phone, false),
  ]) {
    testWidgets(
      'on $name, the thread opens ${split ? 'beside the list' : 'as its own page'} and names the businesses '
      'we share',
      (tester) async {
        final messenger = _Messenger();
        await _open(tester, messenger, size);
        expect(_key('context-thread'), findsOneWidget);
        expect(
          _key(split ? 'messenger-split' : 'messenger-focused'),
          findsOneWidget,
        );
        if (split) {
          expect(
            _key('unified-inbox-list'),
            findsOneWidget,
            reason: 'the list stays beside the thread',
          );
        } else {
          expect(
            _key('context-thread-back'),
            findsOneWidget,
            reason: 'a page of its own has its Back',
          );
        }
        final strip = _key('me-thread-shared');
        expect(
          find.descendant(of: strip, matching: find.text('Atelier')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: strip, matching: find.text('Pézenas')),
          findsOneWidget,
        );
        // under the header, above the messages
        expect(
          tester.getTopLeft(strip).dy,
          lessThan(tester.getTopLeft(find.text('Are you in tomorrow?')).dy),
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('reading the conversation lowers the dock\'s unread count', (
    tester,
  ) async {
    final messenger = _Messenger();
    final router = await pumpMeApp(
      tester,
      workspace: FakeWorkspaceRepository(workspaces: []),
      messenger: messenger,
      size: _desk,
      extraOverrides: [personalShellEnabledProvider.overrideWithValue(true)],
    );
    await goTo(tester, router, '/me/messages');
    expect(_dockSays('2'), isTrue);
    await tester.tap(_key('inbox-entry-c-ana'));
    await tester.pumpAndSettle();
    expect(messenger.reads, contains('c-ana'));
    expect(
      _dockSays('2'),
      isFalse,
      reason: 'the read conversation no longer counts',
    );
  });

  testWidgets(
    'a failed read of the shared businesses says so, and Try again reads them',
    (tester) async {
      final messenger = _Messenger()
        ..sharedFailure = Exception('the home did not answer');
      await _open(tester, messenger, _desk);
      expect(_key('me-thread-shared-failed'), findsOneWidget);
      expect(find.text('Atelier'), findsNothing);
      messenger.sharedFailure = null;
      await tester.tap(_key('me-thread-shared-retry'));
      await tester.pumpAndSettle();
      expect(_key('me-thread-shared-failed'), findsNothing);
      expect(
        find.descendant(
          of: _key('me-thread-shared'),
          matching: find.text('Atelier'),
        ),
        findsOneWidget,
      );
    },
  );
}
