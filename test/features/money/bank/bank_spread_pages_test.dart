// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The review of one movement for three customers as it stands on a page: on a phone, a tablet and a desk with large
// text and long names, and while the app is filmed, where nobody is called by name.
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/spread_bank.dart';

void main() {
  for (final (size, panes) in [(const Size(390, 844), false), (const Size(768, 1024), false), (const Size(1440, 900), true)]) {
    testWidgets('three long names and both buttons stand at ${size.width.toInt()} with text twice as large', (tester) async {
      const long = 'Gesellschaft für nachhaltige Entwicklung und Zusammenarbeit im ländlichen Raum';
      final page = SpreadBank(tester);
      await page.open(
        [spreadInvoice('RE-2026-0001', 16000, '$long A'), spreadInvoice('RE-2026-0002', 7500, '$long B'), spreadInvoice('RE-2026-0003', 1000, '$long C')],
        size: size,
        panes: panes,
        scale: 2,
      );
      await page.press(panes ? 'bank-candidate-set' : 'bank-line-tile-${(await page.line()).id}');
      for (final n in ['1', '2', '3']) {
        expect(spreadKey('bank-review-part-id-RE-2026-000$n'), findsOneWidget);
      }
      expect(spreadKey('bank-match-cancel').hitTestable(), findsOneWidget);
      expect(spreadKey('bank-match-confirm').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await page.press('bank-match-confirm');
      expect((await page.line()).allocations, hasLength(3));
      // what it paid is read and undone at the same size, once the message is gone
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      await page.openLine();
      expect(spreadKey('bank-allocations-close').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('filmed, the review, the list to add from and what was paid call each customer as the lists do', (tester) async {
    final page = SpreadBank(tester);
    const names = ['Ada Lovelace', 'Ben Bright', 'Cem Demir'];
    await page.open(
      [spreadInvoice('A-1', 16000, names[0]), spreadInvoice('B-1', 7500, names[1]), spreadInvoice('C-1', 1000, names[2])],
      filmed: true,
    );
    void nobody() {
      for (final word in names.expand((n) => n.split(' '))) {
        expect(find.textContaining(word), findsNothing);
      }
    }

    String shown(int i) => recordingName('m-${names[i]}', names[i]);
    await page.openLine();
    nobody();
    for (final (i, number) in ['A-1', 'B-1', 'C-1'].indexed) {
      expect(find.text('${shown(i)} · $number'), findsOneWidget);
    }
    await page.press('bank-review-remove-id-C-1');
    await page.press('bank-review-add');
    nobody();
    await page.press('bank-review-back');
    await page.press('bank-match-confirm');
    await page.openLine();
    nobody();
    expect(find.text('${shown(1)} · B-1 · €75.00'), findsOneWidget);
    await page.press('bank-allocation-undo-id-B-1');
    nobody();
    expect(find.text('Undo €75.00 on ${shown(1)} · B-1?'), findsOneWidget);
  });
}
