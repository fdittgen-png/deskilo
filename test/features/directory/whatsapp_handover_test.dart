// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/phone/phone_entry.dart';
import 'package:deskilo/features/directory/domain/conversation_link.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/domain/messenger_kinds.dart';
import 'package:deskilo/features/directory/domain/whatsapp_handover.dart';
import 'package:deskilo/features/directory/presentation/messenger/whatsapp_handover_sheet.dart';
import 'package:deskilo/features/directory/presentation/messenger/whatsapp_handover_strip.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shows the sheet for a conversation with an open and a locked message; what it opens lands in [opened].
Future<void> _pumpSheet(WidgetTester tester, {required bool there, required List<Uri> opened}) => tester.pumpWidget(
      ProviderScope(
        overrides: [
          linkLauncherProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return there;
          }),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: WhatsappHandoverSheet(
              entry: parsePhone('+33612345678'),
              who: 'Bea',
              about: 'About our conversation',
              link: 'https://example.test/#/me/messages?conversation=x',
              messages: const [
                (text: 'Only for you', mine: false, locked: true),
                (text: 'See you on Monday', mine: false, locked: false),
              ],
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('what goes along is shown before it goes, and a message that may not be forwarded stays', (tester) async {
    final opened = <Uri>[];
    await _pumpSheet(tester, there: true, opened: opened);
    expect(find.textContaining('See you on Monday'), findsOneWidget);
    expect(find.textContaining('Only for you'), findsNothing);
    expect(find.byKey(const ValueKey('whatsapp-handover-left')), findsOneWidget);
    expect(opened, isEmpty, reason: 'nothing goes before the person says so');

    await tester.ensureVisible(find.byKey(const ValueKey('whatsapp-handover-open')));
    await tester.tap(find.byKey(const ValueKey('whatsapp-handover-open')));
    await tester.pumpAndSettle();
    expect(opened.single.path, '/33612345678');
    expect(opened.single.queryParameters['text'], contains('Bea: See you on Monday'));
    expect(opened.single.queryParameters['text'], endsWith('conversation=x'));
  });

  testWidgets('WhatsApp not there: the sheet stays and offers the text and the number', (tester) async {
    await _pumpSheet(tester, there: false, opened: []);
    await tester.ensureVisible(find.byKey(const ValueKey('whatsapp-handover-open')));
    await tester.tap(find.byKey(const ValueKey('whatsapp-handover-open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('whatsapp-handover-failed')), findsOneWidget);
    expect(find.byKey(const ValueKey('whatsapp-handover-copy-text')), findsOneWidget);
    expect(find.byKey(const ValueKey('whatsapp-handover-copy-number')), findsOneWidget);
  });

  test('a long text ends after a word within 1000 characters and keeps the way back', () {
    final text = whatsappText(about: 'word ' * 400, link: 'https://example.test/back');
    expect(text.length, lessThanOrEqualTo(WhatsappHandoverRules.maxText));
    expect(text, endsWith('word…\nhttps://example.test/back'));
  });

  test('the link leads back to the same conversation, and a linked installation gives none', () {
    final link = whatsappBackLink((kind: MessageContextKind.space, id: 'c1', source: ''));
    final query = Uri.parse(Uri.parse(link).fragment).queryParameters['conversation'];
    expect(ConversationLink.parse(query)?.contextId, 'c1');
    expect(ConversationLink.parse(query)?.kind, MessageContextKind.space);
    expect(whatsappBackLink((kind: MessageContextKind.space, id: 'c1', source: 'other')), isEmpty);
  });

  test('an answer or a line this app does not know offers nothing', () {
    expect(WhatsappHandover.fromRow(const {'state': 'later'}).state.offered, isFalse);
    expect(MessageNotice.fromJson(const {'kind': 'whatsapp', 'actor_name': 'Bea'})?.kind, NoticeKind.whatsapp);
  });
}
