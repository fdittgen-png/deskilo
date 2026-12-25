// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The review with the fee of the bank on a phone, a tablet and a desk with text twice as large, in five languages, and
// while the app is filmed.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fee_bank.dart';
import '../support/spread_bank.dart';

void main() {
  const long = 'Gesellschaft für nachhaltige Entwicklung und Zusammenarbeit im ländlichen Raum';
  final three = [
    spreadInvoice('A-1', 16000, '$long A', day: 2),
    spreadInvoice('B-1', 7500, '$long B', day: 2),
    spreadInvoice('C-1', 1500, '$long C', day: 2),
  ];

  for (final (size, panes) in [(const Size(390, 844), false), (const Size(768, 1024), false), (const Size(1440, 900), true)]) {
    for (final language in ['en', 'de', 'fr', 'es', 'it']) {
      testWidgets('the fee is ticked, booked half way and taken back at ${size.width} px in $language', (tester) async {
        final page = FeePage(tester);
        await page.open(
          three, size: size, panes: panes, scale: 2, locale: Locale(language), categories: const [feeCharges, feeOther]);
        if (!panes) await page.openLine();
        await page.press(panes ? 'bank-candidate-id-A-1' : 'bank-match-invoice-id-A-1');
        for (final n in ['B-1', 'C-1']) {
          await page.press('bank-review-add');
          await page.press('bank-match-invoice-id-$n');
        }
        await page.press('bank-review-fee');
        expect(tester.getSize(spreadKey('bank-review-fee')).height, greaterThanOrEqualTo(48));
        expect(spreadKey('bank-match-confirm').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        page.fees.refuseInvoices = Exception('no way');
        await page.press('bank-match-confirm');
        expect(await page.booked(), '500');
        expect(tester.getSize(spreadKey('bank-review-fee-back')).height, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
        await page.press('bank-review-fee-back');
        expect(await page.booked(), '');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('filmed, the review with the fee calls each customer as the lists do', (tester) async {
    final page = FeePage(tester);
    await page.open(
      [spreadInvoice('A-1', 16000, 'Ada Lovelace', day: 2), spreadInvoice('B-1', 9000, 'Ben Bright', day: 2)],
      filmed: true,
      categories: const [feeCharges],
    );
    await page.choose(['A-1', 'B-1']);
    await page.press('bank-review-fee');
    page.fees.refuseInvoices = Exception('no way');
    await page.press('bank-match-confirm');
    expect(spreadKey('bank-review-fee-back'), findsOneWidget);
    for (final word in ['Ada', 'Lovelace', 'Ben', 'Bright']) {
      expect(find.textContaining(word), findsNothing);
    }
    await page.press('bank-match-confirm');
    expect((await page.booked(), (await page.line()).allocatedCents), ('500', 25000));
  });
}
