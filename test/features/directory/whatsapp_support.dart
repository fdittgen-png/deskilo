// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the tests of going on in WhatsApp share: a server that writes down what it was asked, and an app around one widget.

import 'package:deskilo/core/demo/data/messenger_repository.dart';
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/phone/phone_entry.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:deskilo/features/directory/presentation/messenger/whatsapp_handover_sheet.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

/// What carries [key].
Finder byKey(String key) => find.byKey(ValueKey(key));

/// Taps what carries [key], scrolled into view, and waits for what it opens or closes.
Future<void> tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(byKey(key));
  await tester.tap(byKey(key));
  await tester.pumpAndSettle();
}

/// A messenger that writes down each call of the way to WhatsApp, in order.
class WhatsappServer extends FakeMessengerRepository {
  final calls = <String>[];

  /// The questions that were sent.
  final asked = <String>[];

  /// The words the server lets go along, by message.
  final words = {'m1': 'See you on Monday'};

  /// The messages the server was asked about last.
  List<String>? about;

  @override
  Future<WhatsappHandover?> whatsappHandover(MessageContextKind kind, String contextId, {List<String>? messages}) async {
    about = messages ?? about;
    final answer = await super.whatsappHandover(kind, contextId, messages: messages);
    if (answer == null) return null;
    return WhatsappHandover(
      answer.state,
      number: answer.number,
      mineShared: answer.mineShared,
      mineOpen: answer.mineOpen,
      asked: answer.asked,
      messages: {for (final id in messages ?? const <String>[]) id: ?words[id]},
    );
  }

  @override
  Future<void> askForWhatsapp(MessageContextKind kind, String contextId, String body, {required String requestId}) async {
    calls.add('ask');
    asked.add(body);
  }

  @override
  Future<void> noteWhatsappHandover(MessageContextKind kind, String contextId) async => calls.add('note');

  @override
  Future<void> shareWhatsapp(MessageContextKind kind, String contextId, {required bool on}) {
    calls.add(on ? 'share' : 'take back');
    return super.shareWhatsapp(kind, contextId, on: on);
  }
}

/// Shows [home] in an app of its own.
Future<void> pumpWhatsapp(WidgetTester tester, Widget home, {List<Override> overrides = const []}) =>
    tester.pumpWidget(ProviderScope(
      retry: (_, _) => null,
      overrides: overrides,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: home),
      ),
    ));

/// The number on the sheet of [pumpSheet].
const sheetNumber = '+33612345678';

/// The messages on it, the newest first.
const sheetMessages = [
  (id: 'm0', text: 'Only for you', mine: false, locked: true),
  (id: 'm1', text: 'See you on Monday', mine: false, locked: false),
  (id: 'm2', text: 'Which day?', mine: true, locked: false),
];

/// The answer of the server while nothing changed.
WhatsappHandover unchanged({String number = sheetNumber}) => WhatsappHandover(
      WhatsappState.ready,
      number: number,
      messages: {for (final m in sheetMessages) if (!m.locked) m.id: m.text},
    );

/// Shows the sheet for [sheetMessages]. What it opens lands in [opened]; [there] is what the system says to it, and [known]
/// whether that can be believed. [fresh] answers for the server at the tap.
Future<void> pumpSheet(
  WidgetTester tester, {
  bool there = true,
  bool known = true,
  bool filmed = false,
  List<Uri>? opened,
  WhatsappFresh? fresh,
  List<WhatsappMessage> messages = sheetMessages,
  WhatsappSubject? subject,
  Clock clock = const SystemClock(),
}) =>
    pumpWhatsapp(
      tester,
      WhatsappHandoverSheet(
        entry: parsePhone(sheetNumber),
        who: 'Bea',
        along: (
          about: 'About our conversation',
          subject: subject,
          messages: messages,
          link: 'https://example.test/#/me/messages?conversation=x',
        ),
        fresh: fresh ?? (_, _) async => unchanged(),
        asked: clock.now(),
      ),
      overrides: [
        recordingPrivacyProvider.overrideWithValue(filmed),
        clockProvider.overrideWithValue(clock), realClockProvider.overrideWithValue(clock),
        linkAnswerKnownProvider.overrideWithValue(known),
        linkLauncherProvider.overrideWithValue((uri) async {
          opened?.add(uri);
          return there;
        }),
      ],
    );

/// A clock a test moves on by hand.
class HandClock implements Clock {
  DateTime instant = DateTime.utc(2026, 7, 15, 12);

  @override
  DateTime now() => instant;
}

/// What stands in the field of the sheet.
String sheetText(WidgetTester tester) => tester
    .widget<EditableText>(find.descendant(of: byKey('whatsapp-handover-text'), matching: find.byType(EditableText)))
    .controller
    .text;
