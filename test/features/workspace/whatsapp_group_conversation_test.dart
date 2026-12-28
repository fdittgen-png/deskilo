// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A group conversation goes on in its WhatsApp group: the text is copied, the last messages only when they are asked for, and who the
// group is not meant for sees nothing of it.
import 'package:deskilo/features/members/domain/whatsapp_group.dart';
import 'package:deskilo/features/members/presentation/widgets/conversation_whatsapp.dart';
import 'package:deskilo/features/workspace/domain/member_note.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/whatsapp_groups.dart';

const _tied = {'talk': 'yoga'};
const _link = 'https://example.org/#/talk';

/// Four messages as a business reads them, the oldest first.
final _newest = [
  for (final (n, words) in const ['one', 'two', 'three', 'four'].indexed)
    MemberNote(id: 'm$n', workspaceId: 'w', fromMemberId: 'a', toMemberId: null, body: words, createdAt: DateTime(2026, 12, 1, 10, n)),
];

/// The words the server gives for the messages asked for; [locked] may not go along.
Future<Map<String, String>> _words(List<String> ids, {Set<String> locked = const {}}) async => {
  for (final note in _newest)
    if (ids.contains(note.id) && !locked.contains(note.id)) note.id: note.body,
};

void main() {
  late List<String> copied;

  /// Shows the way out of the conversation as [groups] give it; what is copied is added to [copied], or refused.
  Future<List<Uri>> show(WidgetTester tester, WhatsappGroupRepository groups, {bool clipboard = true, Locale locale = const Locale('en'), Widget? child}) async {
    copied = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method != 'Clipboard.setData') return null;
      if (!clipboard) throw PlatformException(code: 'denied');
      copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final opened = <Uri>[];
    await pump(
      tester,
      child ?? ConversationWhatsappWay(workspaceId: 'w', conversationId: 'talk', title: 'Mats', newest: const ['m3', 'm2', 'm1', 'm0'], link: (_) async => _link),
      groups,
      opened: opened,
      locale: locale,
    );
    return opened;
  }

  /// Taps the one with [key].
  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  /// The text as it stands in the sheet.
  String text(WidgetTester tester) =>
      tester.widget<EditableText>(find.descendant(of: find.byKey(const ValueKey('whatsapp-send-text')), matching: find.byType(EditableText))).controller.text;

  testWidgets('a conversation tied to a group goes on there: the text is copied, no message goes along unasked', (tester) async {
    final opened = await show(tester, groupsFor('student', tied: _tied, words: (_, ids) => _words(ids)));
    await tap(tester, 'conversation-whatsapp-group');
    expect(text(tester), 'Mats\n$_link');
    expect(find.byKey(const ValueKey('whatsapp-send-restricted')), findsOneWidget, reason: 'only the people of the conversation can open it');
    await tap(tester, 'whatsapp-send-copy');
    expect(copied, ['Mats\n$_link']);
    expect(find.text('Copied. Paste it in the group.'), findsOneWidget);
    expect(opened, isEmpty, reason: 'copying opens nothing');
    await tap(tester, 'whatsapp-send-open');
    expect(opened, [Uri.parse(yoga.link)]);
    expect(copied, hasLength(1), reason: 'opening copies nothing');
  });

  testWidgets('the last messages are the newest ones, in the order they were written', (tester) async {
    await show(tester, groupsFor('student', tied: _tied, words: (_, ids) => _words(ids)));
    await tap(tester, 'conversation-whatsapp-group');
    await tap(tester, 'whatsapp-send-messages');
    expect(text(tester), 'Mats\n> four\n$_link');
    await tap(tester, 'whatsapp-send-count-3');
    expect(text(tester), 'Mats\n> two\n> three\n> four\n$_link');
    await tap(tester, 'whatsapp-send-messages');
    expect(text(tester), 'Mats\n$_link', reason: 'switched off, they leave the text');
  });

  testWidgets('a message that may not be forwarded stays, and one locked since is taken out before anything is copied', (tester) async {
    var locked = {'m2'};
    await show(tester, groupsFor('student', tied: _tied, words: (_, ids) => _words(ids, locked: locked)));
    await tap(tester, 'conversation-whatsapp-group');
    await tap(tester, 'whatsapp-send-messages');
    await tap(tester, 'whatsapp-send-count-2');
    expect(text(tester), 'Mats\n> four\n$_link');
    expect(find.byKey(const ValueKey('whatsapp-send-left')), findsOneWidget);
    locked = {'m2', 'm3'};
    await tap(tester, 'whatsapp-send-copy');
    expect(copied, isEmpty);
    expect(text(tester), 'Mats\n$_link');
    expect(find.byKey(const ValueKey('whatsapp-send-said-changed')), findsOneWidget);
    await tap(tester, 'whatsapp-send-copy');
    expect(copied, ['Mats\n$_link']);
  });

  testWidgets('a copy that failed says so', (tester) async {
    await show(tester, groupsFor('student', tied: _tied), clipboard: false);
    await tap(tester, 'conversation-whatsapp-group');
    await tap(tester, 'whatsapp-send-copy');
    expect(find.byKey(const ValueKey('whatsapp-send-said-notCopied')), findsOneWidget);
  });

  testWidgets('a link replaced between copying and opening: the present one is opened', (tester) async {
    final groups = groupsFor('admin', tied: const {'talk': 'all'});
    final opened = await show(tester, groups);
    await tap(tester, 'conversation-whatsapp-group');
    await tap(tester, 'whatsapp-send-copy');
    const fresh = 'https://chat.whatsapp.com/FreshCode1';
    await groups.save('w', groupId: 'all', requestId: 'r', seen: {'link': everybody.link}, changes: {'link': fresh});
    await tap(tester, 'whatsapp-send-open');
    expect(opened, [Uri.parse(fresh)]);
  });

  testWidgets('who the group is not meant for sees nothing, nor anybody in a conversation without one or with one that is off', (tester) async {
    final off = ManagedWhatsappGroup(id: yoga.id, name: yoga.name, link: yoga.link, audience: yoga.audience, inUse: false);
    for (final groups in [groupsFor('admin', tied: _tied), groupsFor('student'), groupsFor('student', tied: _tied, groups: [off])]) {
      await show(tester, groups);
      expect(find.byType(TextButton), findsNothing);
      expect(tester.getSize(find.byType(ConversationWhatsappWay, skipOffstage: false)).height, 0, reason: 'no gap');
    }
  });

  testWidgets('the administrator ties the conversation to a group, and takes it away', (tester) async {
    final groups = groupsFor('admin');
    await show(tester, groups, child: const ConversationWhatsappChoice(conversationId: 'talk'));
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yoga').last);
    await tester.pumpAndSettle();
    expect((await groups.ofConversation('talk')).tied?.id, 'yoga');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No group').last);
    await tester.pumpAndSettle();
    expect((await groups.ofConversation('talk')).tied, isNull);
  });

  testWidgets('the choice somebody else made meanwhile is not overwritten, and that is said', (tester) async {
    final groups = groupsFor('admin');
    await show(tester, groups, child: const ConversationWhatsappChoice(conversationId: 'talk'));
    await groups.tieConversation('talk', groupId: 'team', seen: null);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yoga').last);
    await tester.pumpAndSettle();
    expect((await groups.ofConversation('talk')).tied?.id, 'team');
    expect(find.textContaining('Somebody else changed this'), findsOneWidget);
  });

  testWidgets('the sheet fits a telephone, a tablet and a desk, in five languages and with large text', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (width, language) in const [(390.0, 'de'), (390.0, 'fr'), (768.0, 'es'), (1440.0, 'it'), (1440.0, 'en')]) {
      tester.view.physicalSize = Size(width, 900);
      await show(tester, groupsFor('student', tied: _tied, words: (_, ids) => _words(ids)), locale: Locale(language));
      await tap(tester, 'conversation-whatsapp-group');
      await tap(tester, 'whatsapp-send-messages');
      await tap(tester, 'whatsapp-send-copy');
      expect(copied, hasLength(1));
      expect(tester.takeException(), isNull);
    }
  });
}
