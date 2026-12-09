// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4746 -- the context thread's rules, apart from its screen.
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/presentation/messenger/context_thread/context_thread_rules.dart';
import 'package:flutter_test/flutter_test.dart';

ContextMessage _message(MessageKind kind, {required bool mine}) =>
    ContextMessage(id: 'm', kind: kind, body: 'hi', mine: mine, createdAt: DateTime.utc(2026, 9, 3));

void main() {
  test('a message that lands while the thread is open is read; the first page is not a landing', () {
    expect(messagesLanded(before: 3, after: 4), isTrue);
    expect(messagesLanded(before: 0, after: 4), isFalse);
    expect(messagesLanded(before: 4, after: 4), isFalse);
  });

  test('older messages are offered after a full page, never in a space thread', () {
    expect(offersEarlierMessages(MessageContextKind.account, fullPage: true), isTrue);
    expect(offersEarlierMessages(MessageContextKind.account, fullPage: false), isFalse);
    expect(offersEarlierMessages(MessageContextKind.space, fullPage: true), isFalse);
  });

  test('the sender may delete their own account or group message, and nothing else', () {
    expect(deletableByMe(_message(MessageKind.accountMessage, mine: true)), isTrue);
    expect(deletableByMe(_message(MessageKind.groupMessage, mine: true)), isTrue);
    expect(deletableByMe(_message(MessageKind.accountMessage, mine: false)), isFalse);
    expect(deletableByMe(_message(MessageKind.inquiryMessage, mine: true)), isFalse);
    expect(deletableByMe(_message(MessageKind.memberNote, mine: true)), isFalse);
  });

  test('references speak about my workspaces that are shared, in my order (0381)', () {
    const mine = [(id: 'w-1', name: 'One'), (id: 'w-2', name: 'Two'), (id: 'w-3', name: 'Three')];
    expect(referenceWorkspaces(mine, shared: {'w-3', 'w-1', 'w-9'}, idOf: (w) => w.id).map((w) => w.id),
        ['w-1', 'w-3']);
    expect(referenceWorkspaces(mine, shared: const {}, idOf: (w) => w.id), isEmpty);
  });
}
