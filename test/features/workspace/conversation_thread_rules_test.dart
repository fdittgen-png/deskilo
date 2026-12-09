// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the conversation thread's rules, apart from its state.
import 'package:deskilo/features/workspace/domain/conversation.dart';
import 'package:deskilo/features/workspace/presentation/widgets/conversation_thread/conversation_thread_rules.dart';
import 'package:flutter_test/flutter_test.dart';

const _names = {'m-me': 'Me', 'm-ana': 'Ana', 'm-bo': 'Bo', 'm-x': ''};
final _left = DateTime.utc(2026, 9);

void main() {
  test('an older page is offered on a full hub page, until one comes back empty (#821)', () {
    expect(offersEarlierPage(hub: true, newest: 199, exhausted: false, loading: false), isTrue);
    expect(offersEarlierPage(hub: true, newest: 150, exhausted: false, loading: false), isFalse);
    expect(offersEarlierPage(hub: false, newest: 200, exhausted: false, loading: false), isFalse);
    expect(offersEarlierPage(hub: true, newest: 200, exhausted: true, loading: false), isFalse);
    expect(offersEarlierPage(hub: true, newest: 200, exhausted: false, loading: true), isFalse);
  });

  final roster = [
    const ConversationParticipant(memberId: 'm-me', isAdmin: false),
    const ConversationParticipant(memberId: 'm-ana', isAdmin: true),
    ConversationParticipant(memberId: 'm-bo', isAdmin: false, leftAt: _left),
    const ConversationParticipant(memberId: 'm-x', isAdmin: false),
  ];

  test('who can be mentioned: active, named, not me', () {
    expect(mentionCandidates(roster, myId: 'm-me', names: _names), [(id: 'm-ana', name: 'Ana')]);
  });

  test('a bubble highlights every named participant', () {
    expect(mentionedNames(roster, _names), {'Me', 'Ana', 'Bo'});
  });

  group('who may post (0383)', () {
    test('an announcement-only group: only an active admin', () {
      expect(postingClosedFor(roster, isGroup: true, announceOnly: true, myId: 'm-me'), isTrue);
      expect(postingClosedFor(roster, isGroup: true, announceOnly: true, myId: 'm-ana'), isFalse);
    });
    test('an open group, or a direct conversation: everybody', () {
      expect(postingClosedFor(roster, isGroup: true, announceOnly: false, myId: 'm-me'), isFalse);
      expect(postingClosedFor(const [], isGroup: false, announceOnly: true, myId: 'm-me'), isFalse);
    });
  });

  test("a group bubble names its sender; a direct one, and mine, do not", () {
    expect(senderNameOf('m-ana', isGroup: true, myId: 'm-me', names: _names), 'Ana');
    expect(senderNameOf('m-me', isGroup: true, myId: 'm-me', names: _names), isNull);
    expect(senderNameOf('m-ana', isGroup: false, myId: 'm-me', names: _names), isNull);
  });

  test('the title: nothing before the conversation is read', () {
    expect(conversationTitle(null, _names, group: 'Group', unknown: '?'), '');
  });
}
