// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Mahnwesen (#472): the pure suggestion rule, the parameterizable
// policy, the Open-tab "Reminder N due" flag, and the reminder LETTER
// generated through the banded report engine.
import 'dart:typed_data';

import 'package:deskilo/core/share/file_sharer.dart';
import 'package:deskilo/core/ui/kit/kit_action_button.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart' show demoDueOn;
import '../../helpers/mock_providers.dart';
import '../../helpers/navigation.dart';
import '../../helpers/screens/invoices.dart' show openInvoice, owedBucketShown, pumpInvoices, seededMoney;

void main() {
  final issued = DateTime.utc(2026, 7);

  group('dueReminderLevel (#472)', () {
    const rules = DunningRules(
      levels: 2,
      betweenDays: 7,
    );

    test('nothing is due before first_after_days', () {
      expect(
        dueReminderLevel(
          issuedAt: issued,
          reminderCount: 0,
          lastReminderAt: null,
          rules: rules,
          at: (now: issued.add(const Duration(days: 13)), today: _day(issued.add(const Duration(days: 13)))),
        ),
        isNull,
      );
    });

    test('level 1 becomes due the day after the term ends', () {
      expect(
        dueReminderLevel(
          issuedAt: issued,
          reminderCount: 0,
          lastReminderAt: null,
          rules: rules,
          at: (now: issued.add(const Duration(days: 15)), today: _day(issued.add(const Duration(days: 15)))),
        ),
        1,
      );
    });

    test('on the frozen due day no reminder is due; the day after, level 1', () {
      final due = _day(issued.add(const Duration(days: 10)));
      int? level(DateTime today) => dueReminderLevel(
        issuedAt: issued,
        reminderCount: 0,
        lastReminderAt: null,
        rules: rules,
        dueOn: due,
        at: (now: today, today: today),
      );
      expect(level(due), isNull);
      expect(level(DateTime(due.year, due.month, due.day + 1)), 1);
    });

    test('the next level waits between_days after the LAST reminder', () {
      final last = issued.add(const Duration(days: 14));
      expect(
        dueReminderLevel(
          issuedAt: issued,
          reminderCount: 1,
          lastReminderAt: last,
          rules: rules,
          at: (now: last.add(const Duration(days: 6)), today: _day(last.add(const Duration(days: 6)))),
        ),
        isNull,
      );
      expect(
        dueReminderLevel(
          issuedAt: issued,
          reminderCount: 1,
          lastReminderAt: last,
          rules: rules,
          at: (now: last.add(const Duration(days: 7)), today: _day(last.add(const Duration(days: 7)))),
        ),
        2,
      );
    });

    test('after the configured number of levels, nothing more is EVER '
        'suggested', () {
      expect(
        dueReminderLevel(
          issuedAt: issued,
          reminderCount: 2,
          lastReminderAt: issued.add(const Duration(days: 60)),
          rules: rules,
          at: (now: issued.add(const Duration(days: 365)), today: _day(issued.add(const Duration(days: 365)))),
        ),
        isNull,
      );
    });
  });

  group('DunningRules', () {
    test('round-trips json; absent keys take the 3/14/14 defaults; '
        'nonsense clamps', () {
      expect(DunningRules.fromJson(const {}), DunningRules.defaults);
      final rules = const DunningRules(
              levels: 4, firstAfterDays: 10, betweenDays: 5)
          .toJson();
      expect(DunningRules.fromJson(rules),
          const DunningRules(levels: 4, firstAfterDays: 10, betweenDays: 5));
      expect(DunningRules.fromJson(const {'levels': 999}).levels, 9);
      expect(DunningRules.fromJson(const {'first_after_days': -3})
          .firstAfterDays, 1);
    });

  });

  testWidgets('an overdue open invoice is flagged "Reminder 1 due" and '
      'the remind action generates the LETTER — not the invoice PDF '
      '(#472)', (tester) async {
    final shared = <({String name, Uint8List bytes})>[];
    final money = await seededMoney(matched: false);
    // 20 days old — past the 14-day default for level 1.
    // Its due day is frozen at issue (Net 10), so it moves with the issue day.
    final issued = kTestNow.subtract(const Duration(days: 20));
    money.invoices[0] = money.invoices[0].copyWith(issuedAt: issued, dueOn: demoDueOn(issued));
    await pumpInvoices(
      tester,
      money: money,
      sharer: ({
        required bytes,
        required fileName,
        required mimeType,
        String? text,
      }) async {
        shared.add((name: fileName, bytes: bytes));
        return FileShareOutcome.sent;
      },
    );
    final invoice = money.invoices.single;

    // #3587 — the home counts the invoice overdue and its page's bottom
    // bar leads with the due reminder (R1-d).
    expect(
      // #4059 — the debt card at desk width, the strip below it.
      owedBucketShown(tester, 'overdue'),
      isTrue,
    );
    await openInvoice(tester, invoice.id);
    expect(
      tester.widget(find.byKey(const ValueKey('invoice-page-remind'))),
      isA<OutlinedButton>(),
      reason: 'the due reminder comes second',
    );
    expect(
      tester.widget(find.byKey(const ValueKey('invoice-page-receive'))),
      isA<KitActionButton>(),
      reason: 'the payment comes first',
    );
    expect(find.text('Share reminder 1'), findsOneWidget);

    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('invoice-page-remind')));
      // #3742 — the reminder reads its rules and template first, then
      // builds, shares and records: let that real work finish.
      for (var i = 0; i < 200 && money.invoiceReminders[invoice.id] == null; i++) {
        await tester.pump();
        await Future<void>.delayed(Duration.zero);
      }
      if (money.invoiceReminders[invoice.id] == null) {
        fail('the reminder was not recorded');
      }
    });
    await tester.pumpAndSettle();

    // The letter went out (its own document, PDF magic bytes), and the
    // reminder was recorded.
    expect(String.fromCharCodes(shared.single.bytes.sublist(0, 5)),
        '%PDF-');
    // #496 — the fixture workspace is German (country DE, no locale
    // configured): the letter resolves to German and says so in its
    // very filename.
    expect(shared.single.name, contains('zahlungserinnerung'));
    expect(money.invoiceReminders[invoice.id], hasLength(1));
    expect(find.text('Reminder recorded.'), findsOneWidget);
  });

  testWidgets('the report editor edits reminder level 1 as its own '
      'document: Reset inserts the Zahlungserinnerung template and Save '
      'stores it per level (#472)', (tester) async {
    final money = await pumpInvoices(tester, money: await seededMoney());

    await tapInvoicingTool(tester, 'invoice-template-button');
    // #4078 — the editor's document chips wrap: each one is in reach.
    await tester.ensureVisible(
      find.byKey(const ValueKey('invoice-template-doc-r1')),
    );
    await tester.tap(find.byKey(const ValueKey('invoice-template-doc-r1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-template-reset')));
    await tester.pump();
    await tester.ensureVisible(
        find.byKey(const ValueKey('invoice-template-save')));
    await tester.tap(find.byKey(const ValueKey('invoice-template-save')));
    await tester.pumpAndSettle();

    final level1 = money.pdfTemplate.reminderBands(1);
    expect(level1, isNotNull);
    expect(level1!.header, contains('Payment reminder'));
    expect(level1.body, contains('{{ reminder_level }}'));
    // The invoice's own bands stayed untouched.
    expect(money.pdfTemplate.invoiceBands.hasBands, isFalse);
  });
}

/// The calendar day of [t], on the test's own calendar.
DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);
