// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1824 — the space thread under the workspace's own switches.
//
// The invariants: with `messageForwarding` on, every bubble offers its
// actions and a forward goes out as a `member_note`; off, no bubble
// offers any. A forwarded note names its origin and a system line is a
// line, not a bubble. With `captureProtection` on the thread holds the
// window's protection; off, it never asks the platform.
import 'package:deskilo/core/capture/capture_protection.dart';
import 'package:deskilo/core/demo/data/conversation_visibility.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/workspace/domain/conversation.dart';
import 'package:deskilo/features/workspace/domain/member_note.dart';
import 'package:deskilo/features/workspace/presentation/widgets/conversation_thread.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

MemberNote note(String id, {String from = 'member-2', int minute = 0}) =>
    MemberNote.fromRow({
      'id': id,
      'workspace_id': 'ws-1',
      'from_member_id': from,
      'to_member_id': null,
      'body': 'body of $id',
      'created_at': DateTime.utc(2026, 7, 15, 8, minute).toIso8601String(),
      'conversation_id': 'c1',
    });

Future<(FakeMessengerRepository, List<String>, CaptureProtection)>
pumpSpaceThread(
  WidgetTester tester, {
  Map<String, dynamic> flags = const {},
  List<MemberNote>? notes,
  ConversationKind kind = ConversationKind.group,
  WhatsappHandover? whatsapp,
}) async {
  const channel = MethodChannel(CaptureProtection.channelName);
  final binary =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <String>[];
  binary.setMockMethodCallHandler(channel, (call) async {
    calls.add(call.method);
    return false;
  });
  addTearDown(() => binary.setMockMethodCallHandler(channel, null));
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: flags)
    ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'}
    ..conversations.add(
      Conversation(
        id: 'c1',
        kind: kind,
        otherMemberId: kind == ConversationKind.group ? null : 'member-2',
        title: kind == ConversationKind.group ? 'Étage 2 group' : '',
        lastAt: DateTime.utc(2026, 7, 15, 8),
      ),
    );
  workspace.conversationMessages['c1'] = notes ?? [note('n1')];
  if (kind == ConversationKind.direct) {
    workspace.participants['c1'] = const [
      ConversationParticipant(memberId: 'member-1', isAdmin: false),
      ConversationParticipant(memberId: 'member-2', isAdmin: false),
    ];
  }
  final messenger = FakeMessengerRepository()
    ..inboxRows.addAll([
      {
        'context_kind': 'space',
        'context_id': 'c1',
        'title': 'Étage 2 group',
        'last_at': '2026-07-15T08:00:00Z',
      },
      {
        'context_kind': 'account',
        'context_id': 'c-ana',
        'title': 'Ana',
        'last_at': '2026-07-15T07:00:00Z',
      },
    ]);
  if (whatsapp != null) messenger.whatsappAnswer = whatsapp;
  messenger.business = workspace.wordsForWhatsapp;
  final protection = CaptureProtection(web: false);
  await pumpApp(tester, const Scaffold(body: ConversationThread(conversationId: 'c1')), overrides: standardTestOverrides(
        workspace: workspace,
        messenger: messenger,
        capture: protection,
      ));
  await tester.pumpAndSettle();
  return (messenger, calls, protection);
}

/// A finger holds the message, a mouse has its ⋯: either opens the message menu, whose last entry is the sheet (#3611).
Future<void> openActions(WidgetTester tester, String id) async {
  await tester.longPress(find.byKey(ValueKey('bubble-$id')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('bubble-menu-$id-actions')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a conversation of two of a business has the way to WhatsApp above it, a group has none', (tester) async {
    const answer = WhatsappHandover(WhatsappState.ready, number: '+33612345678', asked: true);
    await pumpSpaceThread(tester, kind: ConversationKind.direct, whatsapp: answer);
    expect(find.byKey(const ValueKey('whatsapp-handover')), findsOneWidget);
    expect(find.byKey(const ValueKey('whatsapp-asked')), findsOneWidget);
    await pumpSpaceThread(tester, whatsapp: answer);
    expect(find.byKey(const ValueKey('whatsapp-handover')), findsNothing);
    expect(find.byKey(const ValueKey('whatsapp-asked')), findsNothing);
  });

  testWidgets('the newest message of a business conversation goes along to WhatsApp', (tester) async {
    await pumpSpaceThread(tester,
        kind: ConversationKind.direct,
        notes: [note('n1'), note('n2', minute: 5), note('n3', minute: 9)],
        whatsapp: const WhatsappHandover(WhatsappState.ready, number: '+33612345678'));
    await tester.tap(find.byKey(const ValueKey('whatsapp-handover')));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const ValueKey('whatsapp-handover-sheet'));
    expect(find.descendant(of: sheet, matching: find.textContaining('body of n3')), findsOneWidget);
    expect(find.descendant(of: sheet, matching: find.textContaining('body of n1')), findsNothing);
  });

  testWidgets('a business that forwards nothing quotes nothing to WhatsApp', (tester) async {
    await pumpSpaceThread(tester,
        kind: ConversationKind.direct,
        flags: const {'messageForwarding': false},
        whatsapp: const WhatsappHandover(WhatsappState.ready, number: '+33612345678'));
    await tester.tap(find.byKey(const ValueKey('whatsapp-handover')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('whatsapp-handover-left')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('whatsapp-handover-sheet')), matching: find.textContaining('body of n1')), findsNothing);
  });

  testWidgets('with forwarding on, a space message is forwarded as a '
      'member note into another conversation', (tester) async {
    final (messenger, _, _) = await pumpSpaceThread(tester);
    await openActions(tester, 'n1');
    await tester.tap(find.byKey(const ValueKey('message-action-forward')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('forward-target-c1')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('forward-target-c-ana')));
    await tester.pumpAndSettle();
    expect(messenger.forwards, [(messageId: 'n1', target: 'c-ana')]);
    expect(find.text('Forwarded to Ana.'), findsOneWidget);
  });

  testWidgets('with forwarding off, the actions offer no forward', (
    tester,
  ) async {
    await pumpSpaceThread(tester, flags: const {'messageForwarding': false});
    expect(find.byKey(const ValueKey('bubble-n1')), findsOneWidget);
    await openActions(tester, 'n1');
    expect(find.byKey(const ValueKey('message-action-star')), findsOneWidget);
    expect(find.byKey(const ValueKey('message-action-forward')), findsNothing);
  });

  testWidgets('a forwarded note names its origin; a notice is a line', (
    tester,
  ) async {
    final forwarded = MemberNote.fromRow({
      'id': 'n2',
      'workspace_id': 'ws-1',
      'from_member_id': 'member-2',
      'body': 'Can someone look at the heating?',
      'created_at': '2026-07-15T08:05:00Z',
      'conversation_id': 'c1',
      'forwarded_from': {
        'kind': 'account_message',
        'context_label': 'Person to person',
        'author_name': 'Léa M.',
      },
    });
    final notice = MemberNote.fromRow({
      'id': 'n3',
      'workspace_id': 'ws-1',
      'from_member_id': 'member-1',
      'body': '',
      'created_at': '2026-07-15T08:06:00Z',
      'conversation_id': 'c1',
      'notice': {
        'kind': 'forwarded',
        'actor_name': 'Flo',
        'target_label': 'Inquiry · Chauffage Sud',
      },
    });
    await pumpSpaceThread(tester, notes: [note('n1'), forwarded, notice]);
    expect(find.byKey(const ValueKey('forward-origin-n2')), findsOneWidget);
    expect(find.textContaining('written by Léa M.'), findsOneWidget);
    expect(find.byKey(const ValueKey('notice-n3')), findsOneWidget);
    expect(find.byKey(const ValueKey('bubble-n3')), findsNothing);
    expect(
      find.text(
        'Flo forwarded a message of this conversation to '
        'Inquiry · Chauffage Sud.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('capture protection follows the workspace switch', (
    tester,
  ) async {
    final (_, onCalls, on) = await pumpSpaceThread(tester);
    expect(onCalls, ['enable']);
    expect(on.holders, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    expect(onCalls, ['enable', 'disable']);
    expect(on.holders, 0);
    // Off: once the workspace's flags are known the thread lets go. While
    // they are still loading it holds — unknown fails closed.
    final (_, offCalls, off) = await pumpSpaceThread(
      tester,
      flags: const {'captureProtection': false},
    );
    expect(off.holders, 0);
    expect(offCalls.lastOrNull, isNot('enable'));
  });
}
