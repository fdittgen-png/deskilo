// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Going on in WhatsApp from a conversation: nobody is asked, no number is shared and nothing is written into the
// conversation without a tap that says so, and what is shared can be taken back where it is seen.

import 'dart:convert';

import 'package:deskilo/core/backend/connected_installations.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/navigation/feature_sheets.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/directory/data/supabase_messenger_repository.dart';
import 'package:deskilo/features/directory/domain/conversation_link.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/presentation/messenger/message_actions_sheet.dart';
import 'package:deskilo/features/directory/presentation/messenger/whatsapp_handover_sheet.dart';
import 'package:deskilo/features/directory/presentation/messenger/whatsapp_handover_strip.dart';
import 'package:deskilo/features/directory/presentation/messenger/whatsapp_share.dart';
import 'package:deskilo/features/directory/providers/conversation_link_providers.dart';
import 'package:deskilo/features/directory/providers/messenger_providers.dart';
import 'package:deskilo/features/directory/providers/whatsapp_handover_providers.dart';
import 'package:deskilo/features/workspace/domain/member_note_refs.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'whatsapp_support.dart';

const _place = (kind: MessageContextKind.account, id: 'c1', source: '');

/// Shows the header line and the question above the input field of a conversation of two, with a field for the own number
/// whose answer [enter] gives: whether one was saved. What the person writes down lands in [written].
Future<void> _pumpStrip(
  WidgetTester tester,
  WhatsappServer server, {
  List<String>? written,
  List<Uri>? opened,
  bool Function()? enter,
}) async {
  await tester.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      recordingPrivacyProvider.overrideWithValue(false),
      messengerRepositoryProvider.overrideWith((ref, _) => server),
      conversationInstallationProvider.overrideWith((ref, _) => 'inst-1'),
      whatsappNumberOpenerProvider.overrideWithValue((_, {required source}) async => enter?.call() ?? false),
      linkLauncherProvider.overrideWithValue((uri) async {
        opened?.add(uri);
        return true;
      }),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ListView(children: [
          WhatsappHandoverStrip(
            place: _place,
            who: 'Bea',
            messages: const [(id: 'm1', text: 'See you on Monday', mine: false, locked: false)],
            onWrite: (body) async {
              written?.add(body);
              return true;
            },
          ),
          const WhatsappAskedBar(place: _place, who: 'Bea'),
        ]),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

/// The server as an installation of before answers: it knows none of the functions.
class _BeforeWhatsapp implements ConnectedInstallations {
  final _client = SupabaseClient(
    'http://localhost:54321',
    'anon-key',
    httpClient: MockClient((request) async => http.Response(
          jsonEncode({'code': PgCode.pgrstFunctionNotFound, 'message': 'no such function', 'details': null, 'hint': null}),
          404,
          headers: {'content-type': 'application/json'},
          request: request,
        )),
  );

  @override
  Future<T> use<T>(String source, Future<T> Function(SupabaseClient) action) => action(_client);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Opens the menu of one message whose conversation offers the way to WhatsApp; [asked] counts the questions to the server.
Future<void> _openMenu(WidgetTester tester, {required bool locked, required List<int> asked}) async {
  const place = (kind: MessageContextKind.account, id: 'c1', source: '');
  await tester.pumpWidget(ProviderScope(
    overrides: [
      recordingPrivacyProvider.overrideWithValue(false),
      messengerRepositoryProvider.overrideWith((ref, _) => _Known()),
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
  group('no number of the other one to see', () {
    testWidgets('nobody is asked before the person says so, and only asking shares nothing', (tester) async {
      final server = WhatsappServer()..whatsappAnswer = const WhatsappHandover(WhatsappState.theirsMissing);
      await _pumpStrip(tester, server);
      await tapKey(tester, 'whatsapp-handover');
      expect(find.byType(WhatsappAskDialog), findsOneWidget);
      expect(server.calls, isEmpty);
      await tapKey(tester, 'whatsapp-ask-send');
      expect(server.calls, ['ask']);
      expect(server.asked.single, contains('#/me?tab=me'));
      expect(byKey('whatsapp-shared'), findsNothing);
    });

    testWidgets('sharing the own one and asking is one message, and the conversation says that it is shared', (tester) async {
      final server = WhatsappServer()..whatsappAnswer = const WhatsappHandover(WhatsappState.theirsMissing);
      await _pumpStrip(tester, server);
      await tapKey(tester, 'whatsapp-handover');
      await tapKey(tester, 'whatsapp-ask-share');
      expect(server.calls, ['share', 'ask']);
      expect(server.asked.single, contains('I have shared my number'));
      expect(byKey('whatsapp-shared'), findsOneWidget);
    });

    testWidgets('an own number that is open already is not offered to be shared', (tester) async {
      final server = WhatsappServer()..whatsappAnswer = const WhatsappHandover(WhatsappState.theirsMissing, mineOpen: true);
      await _pumpStrip(tester, server);
      await tapKey(tester, 'whatsapp-handover');
      expect(byKey('whatsapp-ask-share'), findsNothing);
      expect(byKey('whatsapp-ask-send'), findsOneWidget);
    });
  });

  testWidgets('what is shared with one person is taken back where it is seen', (tester) async {
    final server = WhatsappServer()..whatsappShared['c1'] = 'Bea';
    await _pumpStrip(tester, server);
    await tapKey(tester, 'whatsapp-shared');
    expect(find.byType(WhatsappSharedDialog), findsOneWidget);
    expect(server.calls, isEmpty);
    await tapKey(tester, 'whatsapp-shared-end');
    expect(server.calls, ['take back']);
    expect(byKey('whatsapp-shared'), findsNothing);
  });

  group('the other one asked for the own number', () {
    testWidgets('one tap shares it with them alone, and the question is gone', (tester) async {
      final server = WhatsappServer()
        ..whatsappAnswer = const WhatsappHandover(WhatsappState.ready, number: sheetNumber, asked: true);
      await _pumpStrip(tester, server);
      expect(find.text('Share my number with Bea'), findsOneWidget);
      await tapKey(tester, 'whatsapp-asked-share');
      expect(server.calls, ['share']);
      expect(byKey('whatsapp-asked'), findsNothing);
      expect(byKey('whatsapp-shared'), findsOneWidget);
    });

    testWidgets('not now puts it away and tells nobody', (tester) async {
      final server = WhatsappServer()
        ..whatsappAnswer = const WhatsappHandover(WhatsappState.ready, number: sheetNumber, asked: true);
      await _pumpStrip(tester, server);
      await tapKey(tester, 'whatsapp-asked-not-now');
      expect(byKey('whatsapp-asked'), findsNothing);
      expect(server.calls, isEmpty);
    });

    testWidgets('without an own number they write it first, and it is shared once it is saved', (tester) async {
      final server = WhatsappServer()..whatsappAnswer = const WhatsappHandover(WhatsappState.mineMissing, asked: true);
      await _pumpStrip(tester, server,
          enter: () {
        expect(server.calls, isEmpty);
        return true;
      });
      await tapKey(tester, 'whatsapp-asked-share');
      expect(server.calls, ['share']);
    });

    testWidgets('left without a number, nothing is shared', (tester) async {
      final server = WhatsappServer()..whatsappAnswer = const WhatsappHandover(WhatsappState.mineMissing, asked: true);
      await _pumpStrip(tester, server);
      await tapKey(tester, 'whatsapp-asked-share');
      expect(server.calls, isEmpty);
      expect(byKey('whatsapp-asked'), findsOneWidget);
    });
  });

  testWidgets('without an own number the way leads to where it is written, and goes on when it is there', (tester) async {
    final server = WhatsappServer()..whatsappAnswer = const WhatsappHandover(WhatsappState.mineMissing);
    await _pumpStrip(tester, server,
        enter: () {
      server.whatsappAnswer = const WhatsappHandover(WhatsappState.ready, number: sheetNumber);
      return true;
    });
    await tapKey(tester, 'whatsapp-handover');
    expect(find.byType(WhatsappHandoverSheet), findsOneWidget);
  });

  testWidgets('saved, but the server still answers without it: the person hears that, and no field opens again', (tester) async {
    final server = WhatsappServer()..whatsappAnswer = const WhatsappHandover(WhatsappState.mineMissing);
    var opened = 0;
    await _pumpStrip(tester, server, enter: () => ++opened > 0);
    await tapKey(tester, 'whatsapp-handover');
    expect(opened, 1);
    expect(find.text('Your number is saved. Please tap “Go on in WhatsApp” again.'), findsOneWidget);
    expect(find.byType(WhatsappHandoverSheet), findsNothing);
  });

  testWidgets('switched off in the business: nothing is offered', (tester) async {
    final server = WhatsappServer()..whatsappAnswer = const WhatsappHandover(WhatsappState.off);
    await _pumpStrip(tester, server);
    expect(byKey('whatsapp-handover'), findsNothing);
  });

  test('an installation that does not know the functions answers that nothing can be said, and shares with nobody', () async {
    final before = SupabaseMessengerRepository(_BeforeWhatsapp(), '');
    expect(await before.whatsappHandover(MessageContextKind.account, 'c1'), isNull);
    expect(await before.whatsappShares(), isEmpty);
  });

  testWidgets('where the server cannot say, nothing is offered', (tester) async {
    await pumpWhatsapp(
      tester,
      const Column(children: [
        WhatsappHandoverStrip(place: _place, who: 'Bea', messages: [], onWrite: _never),
        WhatsappAskedBar(place: _place, who: 'Bea'),
      ]),
      overrides: [whatsappHandoverProvider(_place).overrideWith((ref) async => null)],
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextButton), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('back in DesKilo', () {
    /// Goes on in WhatsApp and comes back.
    Future<void> goAndReturn(WidgetTester tester, WhatsappServer server, {List<String>? written}) async {
      final opened = <Uri>[];
      await _pumpStrip(tester, server, opened: opened, written: written);
      expect(byKey('whatsapp-returned'), findsNothing);
      await tapKey(tester, 'whatsapp-handover');
      await tapKey(tester, 'whatsapp-handover-open');
      expect(opened, hasLength(1));
      expect(server.calls, isEmpty, reason: 'opening alone writes nothing');
      expect(byKey('whatsapp-returned'), findsOneWidget);
    }

    testWidgets('the line is written only after yes, and the question comes once', (tester) async {
      final server = _Known();
      await goAndReturn(tester, server);
      await tapKey(tester, 'whatsapp-returned-yes');
      expect(server.calls, ['note']);
      expect(byKey('whatsapp-returned'), findsNothing);
    });

    testWidgets('closing the question leaves no trace', (tester) async {
      final server = _Known();
      await goAndReturn(tester, server);
      await tapKey(tester, 'whatsapp-returned-close');
      expect(server.calls, isEmpty);
      expect(byKey('whatsapp-returned'), findsNothing);
    });

    testWidgets('writing down what was agreed notes it too, and sends only what the person sends', (tester) async {
      final server = _Known();
      final written = <String>[];
      await goAndReturn(tester, server, written: written);
      await tapKey(tester, 'whatsapp-agreed');
      expect(server.calls, ['note']);
      expect(find.byType(WhatsappAgreedDialog), findsOneWidget);
      expect(written, isEmpty);
      await tester.enterText(byKey('whatsapp-agreed-field'), 'From WhatsApp: Monday at nine');
      await tapKey(tester, 'whatsapp-agreed-send');
      expect(written, ['From WhatsApp: Monday at nine']);
      expect(byKey('whatsapp-agreed'), findsNothing);
    });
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
    await tapKey(tester, 'message-action-whatsapp');
    expect(find.textContaining('See you on Monday'), findsOneWidget);
    await tapKey(tester, 'whatsapp-handover-count-0');
    expect(find.textContaining('See you on Monday'), findsNothing, reason: 'the quotation can be switched off');
    await tapKey(tester, 'whatsapp-handover-open');
    expect(find.byType(WhatsappHandoverSheet), findsNothing, reason: 'WhatsApp is open, the sheet is done');
  });

  testWidgets('a message the server does not answer for stays behind, whatever the app takes it for', (tester) async {
    final server = WhatsappServer()..words.clear();
    await _pumpStrip(tester, server);
    await tapKey(tester, 'whatsapp-handover');
    expect(server.about, ['m1']);
    expect(byKey('whatsapp-handover-left'), findsOneWidget);
    expect(sheetText(tester), isNot(contains('See you on Monday')));
  });

  test('a locked message gives no subject', () {
    final order = recordToken(NoteRecordKind.invoice, '00000000-0000-4000-8000-000000000001', 'INV-7');
    expect(whatsappSubject([(id: 'm1', text: 'About $order', mine: false, locked: true)]), isNull);
    expect(
      whatsappSubject([
        (id: 'm1', text: 'About $order', mine: false, locked: true),
        (id: 'm2', text: recordToken(NoteRecordKind.invoice, '00000000-0000-4000-8000-000000000002', 'INV-8'), mine: true, locked: false),
      ]),
      (id: 'm2', words: 'INV-8'),
    );
  });

  test('a quoted message never goes along inside the answer to it', () {
    expect(whatsappBody('${quoteToken('00000000-0000-4000-8000-000000000003', 'Only for you')}Fine, thanks'), 'Fine, thanks');
    expect(whatsappBody('Look: ${quoteToken('00000000-0000-4000-8000-000000000003', 'Only for you')} and that'), isNot(contains('Only for you')));
    expect(whatsappBody(quoteToken('00000000-0000-4000-8000-000000000003', 'Only for you')), isEmpty);
  });

  test('the link back names the installation, never the way this device reaches it', () {
    const installation = '00000000-0000-4000-8000-0000000000aa';
    final link = whatsappBackLink((kind: MessageContextKind.space, id: 'c1', source: 'https://other.example'), installation);
    final query = Uri.parse(Uri.parse(link).fragment).queryParameters[ConversationLink.parameter];
    final parsed = ConversationLink.parse(query);
    expect(parsed?.contextId, 'c1');
    expect(parsed?.kind, MessageContextKind.space);
    expect(parsed?.source, installation);
    expect(link, isNot(contains('other.example')));
    expect(whatsappBackLink(_place, null), isEmpty, reason: 'without a name there is no link that is right for both');
  });

  test('an answer or a line this app does not know offers nothing', () {
    expect(WhatsappState.fromWire('later').offered, isFalse);
    expect(MessageNotice.fromJson(const {'kind': 'whatsapp', 'actor_name': 'Bea'})?.kind, NoticeKind.whatsapp);
  });
}

/// Nobody writes anything in the test that passes this.
Future<bool> _never(String body) async => throw StateError('nothing is written here');

/// A server that knows the message the strip quotes, so that the sheet finds nothing changed at the tap.
class _Known extends WhatsappServer {
  @override
  Future<WhatsappHandover?> whatsappHandover(MessageContextKind kind, String contextId, {List<String>? messages}) async =>
      unchanged();
}
