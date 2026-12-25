// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2313 — each side of my spaces on Me › Home carries the count of what
// waits for me there, so the app icon's number can be traced to its space
// and environment.
import 'package:deskilo/core/demo/data/messenger_repository.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/me/domain/my_waiting.dart';
import 'package:deskilo/features/me/providers/space_attention_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_my_waiting.dart';
import '../../helpers/which_me.dart';
import 'me_app.dart';

Map<String, dynamic> _row(
  String id,
  String workspace,
  int unread, {
  bool muted = false,
}) => {
  'context_kind': 'space',
  'context_id': id,
  'workspace_id': workspace,
  'unread': unread,
  'last_at': '2026-07-15T08:00:00Z',
  if (muted) ...{'pinned': false, 'muted': true, 'archived': false},
};

void main() {
  group('spaceAttention', () {
    final inbox = mergeInboxes({
      '': [
        _row('c1', 'ws-2', 2),
        _row('c2', 'ws-2', 1),
        _row('c3', 'ws-3', 4, muted: true),
        _row('c4', 'ws-1', 5),
      ],
    });

    test('other spaces count their unread conversations, muted ones '
        'stay quiet', () {
      expect(spaceAttention(inbox: inbox), {'ws-2': 3, 'ws-1': 5});
    });

    test('the space I am in shows exactly the app icon count', () {
      expect(spaceAttention(inbox: inbox, activeId: 'ws-1', activeCount: 1), {
        'ws-2': 3,
        'ws-1': 1,
      });
      expect(spaceAttention(inbox: inbox, activeId: 'ws-1'), {'ws-2': 3});
    });

    test('what waits for my decision is added, except in the space I am in, which counts it already', () {
      const waiting = [
        BusinessWaiting(workspaceId: 'ws-1', count: 4),
        BusinessWaiting(workspaceId: 'ws-2', count: 2),
        BusinessWaiting(workspaceId: 'ws-3', partial: true),
        BusinessWaiting(workspaceId: 'ws-4', count: 1),
      ];
      expect(spaceAttention(inbox: inbox, waiting: waiting, activeId: 'ws-1', activeCount: 6), {
        'ws-1': 6,
        'ws-2': 5,
        'ws-4': 1,
      });
      expect(spaceAttention(inbox: null, waiting: waiting, activeId: 'ws-1'), {'ws-2': 2, 'ws-4': 1});
    });
  });

  testWidgets('Me › Home: the count sits on the side it belongs to', (
    tester,
  ) async {
    final messenger = FakeMessengerRepository()
      ..inboxRows.add(_row('c1', 'ws-2', 2));
    await pumpMeApp(
      tester,
      workspace: twoSpaces(serverDefault: null),
      messenger: messenger,
      extraOverrides: [oldMe()],
    );

    Badge badge(String id) =>
        tester.widget<Badge>(find.byKey(ValueKey('me-space-badge-$id')));
    expect(badge('ws-2').isLabelVisible, isTrue);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('me-space-badge-ws-2')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(badge('ws-1').isLabelVisible, isFalse);
  });

  testWidgets('Me › Home: what waits for me is in the count, and an unread source keeps its words', (tester) async {
    final messenger = FakeMessengerRepository()..inboxRows.add(_row('c1', 'ws-2', 2));
    final waiting = FakeMyWaiting(const [
      BusinessWaiting(workspaceId: 'ws-1', count: 7),
      BusinessWaiting(workspaceId: 'ws-2', count: 3),
    ]);
    await pumpMeApp(
      tester,
      workspace: twoSpaces(serverDefault: null),
      messenger: messenger,
      waiting: waiting,
      extraOverrides: [oldMe()],
    );
    expect(
      find.descendant(of: find.byKey(const ValueKey('me-space-badge-ws-2')), matching: find.text('5')),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel(RegExp('5 notifications wait here')), findsWidgets);
    expect(
      tester.widget<Badge>(find.byKey(const ValueKey('me-space-badge-ws-1'))).isLabelVisible,
      isFalse,
      reason: 'the open space counts what its own inbox says, never this too',
    );
  });
}
