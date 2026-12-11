// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4839 -- in the Demo, a conversation one persona writes in is in both
// personas' Me › Messages lists, and opening it as the other turns the
// sender's tick into a double tick.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:flutter_test/flutter_test.dart';

Future<Map<String, dynamic>?> _row(
  DemoFixture fixture,
  String conversation,
) async => (await fixture.messenger.inbox())
    .where((r) => r['context_id'] == conversation)
    .firstOrNull;

void main() {
  test('a member writes to the administrator: both list the thread, the reader turns the tick double', () async {
    final fixture = DemoFixture.build()..becomePersona(DemoPersona.member);
    final admin = DemoPersona.admin.memberId;
    final conversation = await fixture.workspaces.openDirectConversation(
      'ws-1',
      otherMemberId: admin,
    );
    await fixture.workspaces.sendConversationMessage(
      conversation,
      'Hello Chiara',
    );

    final mine = await _row(fixture, conversation);
    expect(mine?['last_body'], 'Hello Chiara');
    expect(mine?['title'], fixture.workspaces.memberNames[admin]);
    expect(mine?['unread'], 0);

    fixture.becomePersona(DemoPersona.admin);
    final theirs = await _row(fixture, conversation);
    expect(
      theirs?['title'],
      fixture.workspaces.memberNames[DemoPersona.member.memberId],
    );
    expect(theirs?['unread'], 1);
    await fixture.workspaces.markConversationRead(conversation);
    expect((await _row(fixture, conversation))?['unread'], 0);

    fixture.becomePersona(DemoPersona.member);
    final thread = await fixture.workspaces.fetchConversationMessages(
      conversation,
    );
    expect(
      thread.single.readAt,
      isNotNull,
      reason: 'the sender sees the double tick',
    );
  });

  test('the seeded threads are in every participant\'s list, and in nobody else\'s', () async {
    final fixture = DemoFixture.build()..becomePersona(DemoPersona.member);
    expect(await _row(fixture, 'demo-conv-bruno'), isNotNull);
    expect((await _row(fixture, 'demo-conv-studio'))?['title'], 'Studio team');

    fixture.becomePersona(DemoPersona.owner);
    expect((await _row(fixture, 'demo-conv-bruno'))?['unread'], 1);

    fixture.becomePersona(DemoPersona.admin);
    expect(await _row(fixture, 'demo-conv-bruno'), isNull);
    expect(await _row(fixture, 'demo-conv-studio'), isNotNull);
  });
}
