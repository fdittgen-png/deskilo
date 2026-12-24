// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The disposal page: what is due and what is to review, each in words; nothing chosen beforehand, a held record never;
// the question before it; what became of each record, with totals that agree; an answer that was lost, asked for again
// as the same disposal; a later day that only looks ahead. At a phone's and a desk's width, in German, with doubled text
// and with the keyboard open.
import 'dart:async';
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/members/domain/client_record_disposal.dart';
import 'package:deskilo/features/members/presentation/widgets/client_record_disposal_question.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../helpers/pump_app.dart';
import 'client_record_disposal_kit.dart';

const _phone = Size(390, 844);
const _desk = Size(1440, 900);

void main() {
  final en = AppLocalizationsEn();
  final de = AppLocalizationsDe();

  for (final size in [_phone, _desk]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('the list says of each record what will be done, since when, and why one is to review', (tester) async {
        final page = DisposalPage(tester)..seed();
        await page.show(size);
        expect(page.door.days, [null], reason: 'the server says which day is today');
        expect(find.text(en.recordDisposalDue(4)), findsOneWidget);
        final ada = page.key('record-disposal-due-ada');
        Finder on(Finder row, String text) => find.descendant(of: row, matching: find.textContaining(text));
        expect(on(ada, 'Ada Lindner'), findsOneWidget);
        expect(on(ada, en.recordDisposalWillAnonymise), findsOneWidget);
        expect(on(ada, 'Client notes, version 1'), findsOneWidget);
        expect(on(ada, '2026'), findsOneWidget, reason: 'due since 10 March 2026');
        await page.reveal(page.key('record-disposal-due-dan'));
        expect(on(page.key('record-disposal-due-dan'), en.recordDisposalHeld), findsOneWidget);
        expect(page.ticked('dan'), isNull, reason: 'a held record is not chosen');
        await page.reveal(page.key('record-disposal-review-eve'));
        expect(on(page.key('record-disposal-review-eve'), en.recordDisposalNoPolicy), findsOneWidget);
        expect(page.key('record-disposal-tick-eve'), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('nothing is chosen beforehand, all that can go is one tap, and the question counts by action', (tester) async {
        final page = DisposalPage(tester)..seed();
        await page.show(size);
        for (final id in ['ada', 'ben', 'cleo']) {
          await page.reveal(page.key('record-disposal-tick-$id'));
          expect(page.ticked(id), isFalse);
        }
        expect(tester.widget<FilledButton>(page.key('record-disposal-run')).onPressed, isNull);
        await page.tap('record-disposal-all');
        await page.tap('record-disposal-run');
        final question = page.key('record-disposal-question');
        Finder asks(String text) => find.descendant(of: question, matching: find.text(text));
        expect(find.text(en.recordDisposalConfirmTitle(3)), findsOneWidget);
        expect(asks(en.recordDisposalConfirmAnonymise(1)), findsOneWidget);
        expect(asks(en.recordDisposalConfirmErase(1)), findsOneWidget);
        expect(asks(en.recordDisposalConfirmArchive(1)), findsOneWidget);
        expect(asks(en.recordDisposalConfirmFinal), findsOneWidget);
        expect(asks(en.recordDisposalConfirmLeaves), findsOneWidget);
        expect(asks(en.recordDisposalConfirmStays), findsOneWidget);
        expect(asks(en.recordDisposalNotCovered), findsOneWidget);
        await page.tap('record-disposal-cancel');
        expect(page.door.runs, isEmpty, reason: 'nothing goes without the yes');
        expect(tester.takeException(), isNull);
      });

      testWidgets('the outcome names every record chosen, the totals agree, and the list is read anew', (tester) async {
        final page = DisposalPage(tester)..seed();
        page.keeper.broken.add('cleo');
        await page.show(size);
        await page.tap('record-disposal-all');
        await page.tap('record-disposal-run');
        // while the question stands, somebody else writes in Ben's record
        page.keeper.keep(recordOf('ben', 'Ben Okoro', policy: policyOf(DisposalAction.erase), revision: 2));
        await page.tap('record-disposal-confirm');
        expect(page.door.runs.single.$2, ['ada', 'ben', 'cleo']);
        expect(find.text(en.recordDisposalOutcome(3)), findsOneWidget);
        expect(find.text(en.recordDisposalTotals(1, 1, 1)), findsOneWidget);
        expect(find.text(en.recordDisposalNotCovered), findsOneWidget);
        await page.says('ada', en.recordDisposalDoneAnonymise);
        await page.says('ben', en.recordDisposalLeftChanged);
        await page.says('cleo', en.recordDisposalFailed);
        expect(page.keeper.done, {'ada': DisposalAction.anonymise});
        expect(page.door.days, [null, null]);
        await page.reveal(find.text(en.recordDisposalDue(3)));
        await page.tap('record-disposal-tick-ben');
        expect(page.ticked('cleo'), isFalse, reason: 'nothing stays chosen after a disposal');
        await page.tap('record-disposal-close');
        expect(find.text(en.recordDisposalOutcome(3)), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('after a lost answer the page says it does not know, and asks as the same disposal', (tester) async {
        final page = DisposalPage(tester)..seed();
        page.door.lose = 1;
        await page.show(size);
        await page.disposeOfAll();
        expect(find.text(en.recordDisposalOpen), findsOneWidget);
        await page.says('ada', en.recordDisposalOpenRow);
        expect(page.key('record-disposal-run'), findsNothing, reason: 'nothing else is chosen meanwhile');
        await page.tap('record-disposal-ask');
        expect(page.door.runs, hasLength(2));
        expect(page.door.runs.last.$1, page.door.runs.first.$1);
        expect(page.door.runs.last.$2, page.door.runs.first.$2);
        expect(find.text(en.recordDisposalTotals(3, 0, 0)), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('a later day only looks ahead, and today is one tap away', (tester) async {
    final page = DisposalPage(tester)..seed();
    page.keeper.keep(recordOf('fay', 'Fay Wong', policy: policyOf(DisposalAction.erase), created: DateTime.utc(2026, 3, 10)));
    await page.show(_phone);
    expect(find.text(en.recordDisposalDue(4)), findsOneWidget);
    await tester.enterText(find.byType(EditableText).first, '4/1/2027');
    await page.frames();
    expect(page.door.days.last, DateTime(2027, 4));
    expect(page.key('record-disposal-ahead'), findsOneWidget);
    expect(find.text(en.recordDisposalDue(5)), findsOneWidget);
    expect(page.key('record-disposal-run'), findsNothing);
    expect(page.key('record-disposal-all'), findsNothing);
    expect(find.byType(Checkbox), findsNothing);
    await tester.tap(find.text(en.recordDisposalToday));
    await page.frames();
    expect(find.text(en.recordDisposalDue(4)), findsOneWidget);
    expect(page.key('record-disposal-ahead'), findsNothing);
  });

  testWidgets('a list that failed says so with its retry, never as an empty one; a closed page says only that', (tester) async {
    final page = DisposalPage(tester)..seed();
    page.door.failPreview = const SocketException('no connection');
    await page.show(_phone);
    expect(find.text(en.recordDisposalDueNone), findsNothing);
    expect(page.key('record-disposal-failed'), findsOneWidget);
    page.door.failPreview = closedPage;
    await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
    await page.frames();
    expect(page.key('record-disposal-closed'), findsOneWidget);
    expect(find.textContaining('Ada'), findsNothing);
  });

  testWidgets('a day that has passed by the business clock leads back to today', (tester) async {
    final page = DisposalPage(tester)..seed();
    page.door.failPreview = const PostgrestException(message: 'day', code: DkCode.dko01, details: 'day');
    await page.show(_phone);
    expect(find.text(en.recordDisposalDayRefused), findsOneWidget);
    expect(page.key('record-disposal-failed'), findsNothing);
    expect(find.text(en.recordDisposalDueNone), findsNothing);
  });

  testWidgets('the question names one record by its action and says what is final only where it is', (tester) async {
    await pumpApp(tester, const Scaffold());
    final context = tester.element(find.byType(Scaffold));
    final keeper = Keeper()..keep(recordOf('a', 'Ada', policy: policyOf(DisposalAction.archive)));
    final due = (await DisposalDoor(keeper, now: () => DateTime.utc(2026, 12, 24)).preview('ws-1')).due;
    final answer = confirmRecordDisposal(context, due);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(en.recordDisposalConfirmTitle(1)), findsOneWidget);
    expect(find.text(en.recordDisposalConfirmArchive(1)), findsOneWidget);
    expect(find.text(en.recordDisposalConfirmFinal), findsNothing);
    expect(find.text(en.recordDisposalConfirmLeaves), findsNothing);
    await tester.tap(find.byKey(const ValueKey('record-disposal-cancel')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(await answer, isFalse);
  });

  testWidgets('with nothing due and nothing to review both are said', (tester) async {
    final page = DisposalPage(tester);
    await page.show(_phone);
    expect(find.text(en.recordDisposalDueNone), findsOneWidget);
    expect(find.text(en.recordDisposalReviewNone), findsOneWidget);
    expect(page.key('record-disposal-run'), findsNothing);
  });

  testWidgets('a disposal the server undid did nothing; one refused after a lost answer stays open', (tester) async {
    final page = DisposalPage(tester)..seed();
    page.door.stop = 1;
    await page.show(_phone);
    await page.disposeOfAll();
    expect(find.text(en.recordDisposalNotDone), findsOneWidget);
    expect(page.keeper.done, isEmpty);
    page.door.lose = 1;
    await page.tap('record-disposal-run');
    await page.tap('record-disposal-confirm');
    page.open = false;
    await page.tap('record-disposal-ask');
    expect(find.text(en.recordDisposalOpenClosed), findsOneWidget, reason: 'the first sending may have been done');
    page.open = true;
    await page.tap('record-disposal-due-now');
    expect(find.text(en.recordDisposalDue(1)), findsOneWidget, reason: 'the held one is left');
  });

  testWidgets('while the records are being disposed of the page says so and takes no second one', (tester) async {
    final page = DisposalPage(tester)..seed();
    page.door.gate = Completer<void>();
    await page.show(_phone);
    await page.disposeOfAll();
    expect(find.text(en.recordDisposalRunning), findsOneWidget);
    expect(page.key('record-disposal-run'), findsNothing);
    page.door.gate!.complete();
    await page.frames();
    expect(find.text(en.recordDisposalTotals(3, 0, 0)), findsOneWidget);
  });

  testWidgets('a disposal belongs to the person who sent it: whoever signs in next does not see its outcome', (tester) async {
    final page = DisposalPage(tester)..seed();
    page.door.gate = Completer<void>();
    await page.show(_phone);
    await page.disposeOfAll();
    page.session.change('user-2');
    await page.frames();
    expect(find.text(en.recordDisposalRunning), findsNothing);
    page.door.gate!.complete();
    await page.frames();
    expect(find.text(en.recordDisposalOutcome(3)), findsNothing);
    expect(find.text(en.recordDisposalDue(1)), findsOneWidget, reason: 'the list is read again: only the held one is left');
  });

  testWidgets('words of a newer server are said neutrally, cannot be chosen, and break nothing', (tester) async {
    final page = DisposalPage(tester)..seed();
    page.door.shows = (own) => DisposalPreview(
        today: own.today,
        day: own.day,
        due: [
          for (final d in own.due)
            if (d.record.recordId == 'ben')
              DueRecord(record: d.record, action: DisposalAction.unknown, cause: d.cause, dueOn: d.dueOn)
            else
              d,
        ],
        dueTotal: 260,
        toReview: [
          for (final r in own.toReview) ReviewRecord(record: r.record, reason: DisposalReviewReason.unknown),
        ],
        toReviewTotal: own.toReviewTotal,
      );
    page.door.answers = (own) => const DisposalAnswer({'ada': DisposalLeftOut(DisposalLeftOutReason.unknown)});
    await page.show(_phone);
    expect(find.text(en.recordDisposalShown(4, 260)), findsOneWidget);
    await page.disposeOfAll();
    expect(page.door.runs.single.$2, ['ada', 'cleo']);
    expect(find.text(en.recordDisposalTotals(0, 1, 0)), findsOneWidget);
    expect(find.text(en.recordDisposalTotalUntold(1)), findsOneWidget);
    await page.says('ada', en.recordDisposalLeftOther);
    await page.says('cleo', en.recordDisposalUntold);
    await page.reveal(page.key('record-disposal-due-ben'));
    expect(page.ticked('ben'), isNull);
    await page.reveal(find.text(en.recordDisposalReviewOther));
  });

  testWidgets('while the app is filmed no client is named', (tester) async {
    final page = DisposalPage(tester)..seed();
    await page.show(_phone, filmed: true);
    expect(page.key('record-disposal-due-ada'), findsOneWidget);
    expect(find.textContaining('Lindner'), findsNothing);
  });

  testWidgets('in German with doubled text the whole way fits a phone', (tester) async {
    final page = DisposalPage(tester)..seed();
    await page.show(_phone, locale: const Locale('de'), textScale: 2);
    await page.disposeOfAll();
    expect(find.text(de.recordDisposalOutcome(3)), findsOneWidget);
    await page.reveal(find.text(de.recordDisposalNoPolicy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('in German with the keyboard open the day is typed and read', (tester) async {
    final page = DisposalPage(tester)..seed();
    tester.view.viewInsets = const FakeViewPadding(bottom: 336);
    addTearDown(tester.view.resetViewInsets);
    await page.show(_phone, locale: const Locale('de'), textScale: 2);
    await page.reveal(find.byType(EditableText));
    await tester.showKeyboard(find.byType(EditableText).first);
    await tester.enterText(find.byType(EditableText).first, '1.4.2027');
    await page.frames();
    expect(page.door.days.last, DateTime(2027, 4));
    expect(tester.getRect(find.byType(EditableText).first).bottom, lessThan(844 - 336));
    expect(tester.takeException(), isNull);
  });
}
