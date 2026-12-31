// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page of a supplier's bill says: a supplier without a number by its name alone, the VAT of a line in words,
// and after an approval whether the bill is owed now or waits because it differs from the goods accepted.
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'decide_alone_kit.dart';

void main() {
  final en = AppLocalizationsEn();

  /// The bill of Olga's business, from the supplier numbered [number].
  PurchaseDetail coffee(String? number) => PurchaseDetail(
    summary: OwnBusiness.bill.summary,
    revision: 1,
    lines: const [PurchaseLine(lineNo: 1, description: 'Coffee', grossCents: 6480, netCents: 5400, taxCents: 1080)],
    sources: const [],
    supplierName: 'Torréfacteur du Midi',
    supplierNumber: number,
  );

  testWidgets('a supplier without a number is named alone; the VAT of a line is told in words', (tester) async {
    for (final (number, shown) in [(null, 'Torréfacteur du Midi'), ('', 'Torréfacteur du Midi'), ('4', '4 · Torréfacteur du Midi')]) {
      final business = OwnBusiness()..purchases.held[0] = coffee(number);
      await business.open(tester, Entrance.page);
      expect(find.text(en.labelWithValue(en.purchasesSupplier, shown)), findsOneWidget, reason: '$number');
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('purchase-line-1')),
          matching: find.textContaining(en.labelWithValue(en.purchasesTaxField, '€10.80')),
        ),
        findsOneWidget,
      );
    }
  });

  for (final (accepted, notice) in [(null, en.purchasesApprovedDone), (4950, en.purchasesApprovedHeld)]) {
    testWidgets('after an approval, goods accepted for ${accepted ?? 'no order'}: "$notice"', (tester) async {
      final business = OwnBusiness();
      if (accepted != null) {
        business.purchases.orderOfBill = (_) => (orderId: 'order', acceptedCents: accepted, acceptedGrossCents: null, acceptedLines: 1, currency: 'EUR');
      }
      await business.open(tester, Entrance.page);
      await tester.tap(approveButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(business.state, PurchaseState.approved);
      expect(find.descendant(of: find.byType(SnackBar), matching: find.text(notice)), findsOneWidget);
    });
  }
}
