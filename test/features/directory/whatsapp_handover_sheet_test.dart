// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet before WhatsApp: a person sees and changes what leaves DesKilo, a message its author locked never leaves, the
// server is asked again at the tap, and nothing is said to be done that was not.

import 'dart:async';

import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/features/directory/domain/messenger.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'whatsapp_support.dart';

/// Takes over the clipboard: what is copied lands in the answer, or the system refuses with [refusal].
List<String> _clipboard(WidgetTester tester, {PlatformException? refusal}) {
  final copied = <String>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method != 'Clipboard.setData') return null;
    if (refusal != null) throw refusal;
    copied.add((call.arguments as Map<Object?, Object?>)['text']! as String);
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return copied;
}

void main() {
  testWidgets('what goes along is shown before it goes, and a message that may not be forwarded stays', (tester) async {
    final opened = <Uri>[];
    await pumpSheet(tester, opened: opened);
    expect(find.textContaining('See you on Monday'), findsOneWidget);
    expect(find.textContaining('Only for you'), findsNothing);
    expect(byKey('whatsapp-handover-left'), findsOneWidget);
    expect(opened, isEmpty, reason: 'nothing goes before the person says so');

    await tapKey(tester, 'whatsapp-handover-open');
    expect(opened.single.path, '/33612345678');
    expect(opened.single.queryParameters['text'], contains('Bea: See you on Monday'));
    expect(opened.single.queryParameters['text'], endsWith('conversation=x'));
  });

  testWidgets('another number of messages leaves the words of the person alone', (tester) async {
    await pumpSheet(tester);
    await tester.enterText(byKey('whatsapp-handover-text'), '${sheetText(tester)}\nShall we say nine?');
    await tapKey(tester, 'whatsapp-handover-count-2');
    expect(sheetText(tester), allOf(contains('Which day?'), contains('See you on Monday'), contains('Shall we say nine?')));
    await tapKey(tester, 'whatsapp-handover-count-0');
    expect(sheetText(tester), isNot(contains('Monday')));
    expect(sheetText(tester), allOf(contains('About our conversation'), contains('Shall we say nine?')));
  });

  testWidgets('one switch takes the whole context out and brings it back', (tester) async {
    await pumpSheet(tester);
    final whole = sheetText(tester);
    await tapKey(tester, 'whatsapp-handover-context');
    expect(sheetText(tester), isEmpty);
    expect(byKey('whatsapp-handover-count'), findsNothing);
    await tapKey(tester, 'whatsapp-handover-context');
    expect(sheetText(tester), whole);
  });

  testWidgets('another number at the tap: nothing opens before the person saw it', (tester) async {
    final opened = <Uri>[];
    await pumpSheet(tester, opened: opened, fresh: (_) async => unchanged(number: '+33699999999'));
    await tapKey(tester, 'whatsapp-handover-open');
    expect(opened, isEmpty);
    expect(byKey('whatsapp-handover-said-changed'), findsOneWidget);
    await tapKey(tester, 'whatsapp-handover-open');
    expect(opened.single.path, '/33699999999');
  });

  testWidgets('a number that is hidden at the tap opens and copies nothing', (tester) async {
    final opened = <Uri>[];
    await pumpSheet(tester, opened: opened, fresh: (_) async => const WhatsappHandover(WhatsappState.theirsMissing));
    await tapKey(tester, 'whatsapp-handover-open');
    expect(byKey('whatsapp-handover-said-gone'), findsOneWidget);
    expect(find.textContaining('12 34 56 78'), findsNothing);
    await tapKey(tester, 'whatsapp-handover-open');
    expect(opened, isEmpty);
    expect(byKey('whatsapp-handover-copy-number'), findsNothing);
  });

  testWidgets('a message that was locked or taken back at the tap goes out of the text first', (tester) async {
    final opened = <Uri>[];
    final asked = <String>[];
    await pumpSheet(tester, opened: opened, fresh: (messages) async {
      asked.addAll(messages);
      return const WhatsappHandover(WhatsappState.ready, number: sheetNumber);
    });
    await tapKey(tester, 'whatsapp-handover-open');
    expect(asked, ['m1'], reason: 'only what goes along is asked for');
    expect(opened, isEmpty);
    expect(sheetText(tester), isNot(contains('See you on Monday')));
    expect(byKey('whatsapp-handover-said-changed'), findsOneWidget);
  });

  testWidgets('a server that cannot be asked opens nothing, and the text stays', (tester) async {
    final opened = <Uri>[];
    await pumpSheet(tester, opened: opened, fresh: (_) async => null);
    await tapKey(tester, 'whatsapp-handover-open');
    expect(opened, isEmpty);
    expect(byKey('whatsapp-handover-said-notAsked'), findsOneWidget);
    expect(sheetText(tester), contains('See you on Monday'));
  });

  testWidgets('WhatsApp not there: the sheet stays and offers the text and the number', (tester) async {
    final copied = _clipboard(tester);
    await pumpSheet(tester, there: false);
    expect(byKey('whatsapp-handover-copy-text'), findsNothing);
    await tapKey(tester, 'whatsapp-handover-open');
    expect(byKey('whatsapp-handover-said-notOpened'), findsOneWidget);
    await tapKey(tester, 'whatsapp-handover-copy-text');
    expect(copied.single, contains('See you on Monday'));
    expect(byKey('whatsapp-handover-said-copied'), findsOneWidget);
    await tapKey(tester, 'whatsapp-handover-copy-number');
    expect(copied.last, sheetNumber);
  });

  testWidgets('a browser does not say whether it opened: the text can be copied, and the next tap opens at once', (tester) async {
    final opened = <Uri>[];
    var questions = 0;
    await pumpSheet(tester, known: false, opened: opened, fresh: (_) async {
      questions++;
      return unchanged();
    });
    await tapKey(tester, 'whatsapp-handover-open');
    expect(byKey('whatsapp-handover-said-unsure'), findsOneWidget);
    expect(byKey('whatsapp-handover-copy-text'), findsOneWidget);
    await tapKey(tester, 'whatsapp-handover-open');
    expect(opened, hasLength(2));
    expect(questions, 1, reason: 'a question between the tap and the page is what makes a browser block it');
  });

  testWidgets('a refused copy is not said to be done, and the trace keeps no word of it', (tester) async {
    unawaited(TraceLogger.instance.clear());
    _clipboard(tester, refusal: PlatformException(code: 'denied', message: 'See you on Monday $sheetNumber'));
    await pumpSheet(tester, there: false);
    await tapKey(tester, 'whatsapp-handover-open');
    await tapKey(tester, 'whatsapp-handover-copy-text');
    expect(byKey('whatsapp-handover-said-copied'), findsNothing);
    expect(byKey('whatsapp-handover-said-notCopied'), findsOneWidget);
    final traced = TraceLogger.instance.entries.map((e) => '${e.message} ${e.error}').join('\n');
    expect(traced, contains('copy for whatsapp failed'));
    expect(traced, isNot(anyOf(contains('Monday'), contains('33612345678'))));
  });

  testWidgets('while the screen is filmed the sheet shows no name, no text and no number', (tester) async {
    await pumpSheet(tester, filmed: true);
    await tester.pumpAndSettle();
    expect(find.textContaining('Bea'), findsNothing);
    expect(find.textContaining('Monday'), findsNothing);
    expect(find.textContaining('About our conversation'), findsNothing);
    expect(byKey('whatsapp-handover-open'), findsNothing);
    expect(byKey('whatsapp-handover-filmed'), findsOneWidget);
  });

  group('the text', () {
    const link = 'https://example.test/back';

    test('of a long quotation ends after a word, and the way back stays', () {
      final text = WhatsappDraft(about: 'About us', link: link).start({'m1': 'word ' * 400});
      expect(text.length, lessThanOrEqualTo(WhatsappHandoverRules.maxText));
      expect(text, endsWith('word…\n$link'));
    });

    test('of five long quotations has room for each and for the way back', () {
      final text = WhatsappDraft(about: 'word ' * 400, link: link).start({for (var i = 0; i < 5; i++) 'm$i': 'n$i ${'word ' * 400}'});
      expect(text.length, lessThanOrEqualTo(WhatsappHandoverRules.maxText));
      expect([for (var i = 0; i < 5; i++) text.contains('n$i ')], everyElement(isTrue));
      expect(text, endsWith(link));
    });

    test('keeps a quotation the person changed, whatever they choose then', () {
      final draft = WhatsappDraft(about: 'About us', link: link);
      final text = draft.start({'m1': 'See you on Monday'}).replaceFirst('Monday', 'Tuesday');
      expect(draft.requote(text, {'m2': 'Which day?', 'm1': 'See you on Monday'}),
          allOf(contains('Tuesday'), contains('Which day?'), isNot(contains('Monday'))));
    });

    test('has the context around what was written while it was out', () {
      final draft = WhatsappDraft(about: 'About us', link: link);
      expect(draft.withoutContext(draft.start({'m1': 'Monday'})), isEmpty);
      expect(draft.withContext('Shall we say nine?'), 'About us\n> Monday\nShall we say nine?\n$link');
    });
  });
}
