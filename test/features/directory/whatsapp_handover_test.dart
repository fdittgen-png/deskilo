// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Going on in WhatsApp: a person sees what leaves DesKilo before it leaves, a message its author locked never does, in no
// form, and nobody is asked, and nothing is written into the conversation, without a tap that says so.

import 'package:deskilo/core/demo/data/messenger_repository.dart';
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/phone/phone_entry.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/directory/domain/conversation_link.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/presentation/messenger/message_actions_sheet.dart';
import 'package:deskilo/features/directory/presentation/messenger/whatsapp_handover_sheet.dart';
import 'package:deskilo/features/directory/presentation/messenger/whatsapp_handover_strip.dart';
import 'package:deskilo/features/directory/providers/messenger_providers.dart';
import 'package:deskilo/features/directory/providers/whatsapp_handover_providers.dart';
import 'package:deskilo/features/workspace/domain/member_note_refs.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shows the sheet for a conversation with an open and a locked message; what it opens lands in [opened].
Future<void> _pumpSheet(WidgetTester tester, {required bool there, required List<Uri> opened, bool filmed = false}) =>
    tester.pumpWidget(
      ProviderScope(
        overrides: [
          recordingPrivacyProvider.overrideWithValue(filmed),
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

/// A server that writes down what it was asked to send.
class _Server extends FakeMessengerRepository {
  final asked = <String>[];

  @override
  Future<void> askForWhatsapp(
    MessageContextKind kind,
    String contextId,
    String body, {
    required String requestId,
  }) async =>
      asked.add(body);
}

/// Taps what carries [key], scrolled into view, and waits for what it opens or closes.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

const _place = (kind: MessageContextKind.account, id: 'c1', source: '');

/// Shows the header line of a conversation of two; what the person writes down lands in [written].
Future<ProviderContainer> _pumpStrip(WidgetTester tester, _Server server, List<String> written) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      recordingPrivacyProvider.overrideWithValue(false),
      messengerRepositoryProvider.overrideWith((ref, _) => server),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: WhatsappHandoverStrip(
          place: _place,
          who: 'Bea',
          messages: const [],
          onWrite: (body) async {
            written.add(body);
            return true;
          },
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(WhatsappHandoverStrip)));
}

/// Opens the menu of one message whose conversation offers the way to WhatsApp; [asked] counts the questions to the server.
Future<void> _openMenu(WidgetTester tester, {required bool locked, required List<int> asked}) async {
  const place = (kind: MessageContextKind.account, id: 'c1', source: '');
  await tester.pumpWidget(ProviderScope(
    overrides: [
      recordingPrivacyProvider.overrideWithValue(false),
      messengerRepositoryProvider.overrideWith((ref, _) => FakeMessengerRepository()),
      linkLauncherProvider.overrideWithValue((uri) async => true),
      whatsappHandoverProvider(place).overrideWith((ref) async {
        asked.add(1);
        return const WhatsappHandover(WhatsappState.ready, number: '+33612345678');
      }),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Consumer(builder: (context, ref, _) {
          ref.watch(whatsappHandoverProvider(place));
          return TextButton(
            onPressed: () => showMessageActions(
              context,
              ref,
              MessageRef(
                kind: MessageKind.accountMessage,
                messageId: 'm1',
                contextKind: MessageContextKind.account,
                contextId: 'c1',
                mine: false,
                noForward: locked,
                body: 'See you on Monday',
              ),
            ),
            child: const Text('menu'),
          );
        }),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.text('menu'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('no number to show: nobody is asked before the person says so', (tester) async {
    final server = _Server()..whatsappAnswer = const WhatsappHandover(WhatsappState.theirsMissing);
    await _pumpStrip(tester, server, []);
    await _tap(tester, 'whatsapp-handover');
    expect(find.byType(WhatsappAskDialog), findsOneWidget);
    expect(server.asked, isEmpty);
    await _tap(tester, 'whatsapp-ask-send');
    expect(server.asked.single, contains('#/settings'));
  });

  testWidgets('switched off in the business: nothing is offered', (tester) async {
    final server = _Server()..whatsappAnswer = const WhatsappHandover(WhatsappState.off);
    await _pumpStrip(tester, server, []);
    expect(find.byKey(const ValueKey('whatsapp-handover')), findsNothing);
  });

  testWidgets('after the return the person writes down what was agreed, one time', (tester) async {
    final written = <String>[];
    final container = await _pumpStrip(tester, _Server(), written);
    expect(find.byKey(const ValueKey('whatsapp-agreed')), findsNothing);
    container.read(whatsappReturnsProvider.notifier).left(_place);
    await tester.pumpAndSettle();
    await _tap(tester, 'whatsapp-agreed');
    expect(find.byType(WhatsappAgreedDialog), findsOneWidget);
    expect(written, isEmpty);
    await tester.enterText(find.byKey(const ValueKey('whatsapp-agreed-field')), 'From WhatsApp: Monday at nine');
    await _tap(tester, 'whatsapp-agreed-send');
    expect(written, ['From WhatsApp: Monday at nine']);
    expect(find.byKey(const ValueKey('whatsapp-agreed')), findsNothing);
  });

  testWidgets('a locked message has no way to WhatsApp in its menu, and nobody asks for a number', (tester) async {
    final asked = <int>[];
    await _openMenu(tester, locked: true, asked: asked);
    expect(find.byKey(const ValueKey('message-actions-sheet')), findsOneWidget);
    expect(find.byKey(const ValueKey('message-action-whatsapp')), findsNothing);
    expect(asked, hasLength(1), reason: 'the header asked for the conversation; the menu asks nothing');
  });

  testWidgets('a message that may be forwarded has the way, and the sheet shows it', (tester) async {
    await _openMenu(tester, locked: false, asked: []);
    await _tap(tester, 'message-action-whatsapp');
    expect(find.textContaining('See you on Monday'), findsOneWidget);
    await _tap(tester, 'whatsapp-handover-count-0');
    expect(find.textContaining('See you on Monday'), findsNothing, reason: 'the quotation can be switched off');
    await _tap(tester, 'whatsapp-handover-open');
    expect(find.byType(WhatsappHandoverSheet), findsNothing, reason: 'WhatsApp is open, the sheet is done');
  });

  testWidgets('while the screen is filmed the sheet shows no name, no text and no number', (tester) async {
    await _pumpSheet(tester, there: true, opened: [], filmed: true);
    await tester.pumpAndSettle();
    expect(find.textContaining('Bea'), findsNothing);
    expect(find.textContaining('Monday'), findsNothing);
    expect(find.textContaining('About our conversation'), findsNothing);
    expect(find.byKey(const ValueKey('whatsapp-handover-open')), findsNothing);
    expect(find.byKey(const ValueKey('whatsapp-handover-filmed')), findsOneWidget);
  });

  test('a locked message gives no subject', () {
    final order = recordToken(NoteRecordKind.invoice, '00000000-0000-4000-8000-000000000001', 'INV-7');
    expect(whatsappSubject([(text: 'About $order', mine: false, locked: true)]), isEmpty);
    expect(
      whatsappSubject([
        (text: 'About $order', mine: false, locked: true),
        (text: recordToken(NoteRecordKind.invoice, '00000000-0000-4000-8000-000000000002', 'INV-8'), mine: true, locked: false),
      ]),
      'INV-8',
    );
  });

  test('a quoted message never goes along inside the answer to it', () {
    expect(whatsappBody('${quoteToken('00000000-0000-4000-8000-000000000003', 'Only for you')}Fine, thanks'), 'Fine, thanks');
    expect(whatsappBody('Look: ${quoteToken('00000000-0000-4000-8000-000000000003', 'Only for you')} and that'), isNot(contains('Only for you')));
    expect(whatsappBody(quoteToken('00000000-0000-4000-8000-000000000003', 'Only for you')), isEmpty);
  });

  testWidgets('what goes along is shown before it goes, and a message that may not be forwarded stays', (tester) async {
    final opened = <Uri>[];
    await _pumpSheet(tester, there: true, opened: opened);
    expect(find.textContaining('See you on Monday'), findsOneWidget);
    expect(find.textContaining('Only for you'), findsNothing);
    expect(find.byKey(const ValueKey('whatsapp-handover-left')), findsOneWidget);
    expect(opened, isEmpty, reason: 'nothing goes before the person says so');

    await _tap(tester, 'whatsapp-handover-open');
    expect(opened.single.path, '/33612345678');
    expect(opened.single.queryParameters['text'], contains('Bea: See you on Monday'));
    expect(opened.single.queryParameters['text'], endsWith('conversation=x'));
  });

  testWidgets('WhatsApp not there: the sheet stays and offers the text and the number', (tester) async {
    await _pumpSheet(tester, there: false, opened: []);
    await _tap(tester, 'whatsapp-handover-open');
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
    expect(WhatsappState.fromWire('later').offered, isFalse);
    expect(MessageNotice.fromJson(const {'kind': 'whatsapp', 'actor_name': 'Bea'})?.kind, NoticeKind.whatsapp);
  });
}
