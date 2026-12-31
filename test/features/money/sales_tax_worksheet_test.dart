// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2362 -- the VAT declarations screen offers the sales-tax worksheet of the
// period to a seller whose country's issuing gate says `sales_tax` (and not
// to anyone else), and saves the server's figures as a CSV; a period with no
// sales-tax invoice says so instead of saving an empty file.
import 'dart:convert';

import 'package:deskilo/core/demo/data/sales_tax_repository.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/sales_tax_return.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sales_tax_page.dart';

void main() {
  const button = ValueKey('sales-tax-worksheet-csv');
  late TaxReferenceSet previous;

  setUp(() {
    previous = ActiveTaxReference.current;
    ActiveTaxReference.install(withUsGate(previous));
  });
  tearDown(() => ActiveTaxReference.install(previous));

  testWidgets('a US seller saves the worksheet of the period', (tester) async {
    final sales = FakeSalesTaxRepository()
      ..rows.add(
        const SalesTaxReturnRow(
          state: 'NY',
          line: SalesTaxLine.taxable,
          baseCents: 10000,
          taxCents: 888,
          invoiceCount: 1,
        ),
      );
    final saved = await openSalesTaxPage(
      tester,
      country: 'US',
      currency: 'USD',
      sales: sales,
    );
    await tester.ensureVisible(find.byKey(button));
    await tester.tap(find.byKey(button));
    await tester.pumpAndSettle();
    expect(saved, hasLength(1));
    expect(saved.single.name, startsWith('sales-tax-worksheet-'));
    expect(
      utf8.decode(saved.single.bytes),
      contains('"NY",taxable,,,,100.00,8.88,1'),
    );
  });

  testWidgets('a period with nothing to state saves nothing and says so', (
    tester,
  ) async {
    final saved = await openSalesTaxPage(
      tester,
      country: 'US',
      currency: 'USD',
      sales: FakeSalesTaxRepository(),
    );
    await tester.ensureVisible(find.byKey(button));
    await tester.tap(find.byKey(button));
    await tester.pumpAndSettle();
    expect(saved, isEmpty);
    expect(
      find.text('No sales-tax invoice was issued in this period.'),
      findsOneWidget,
    );
  });

  testWidgets('a seller under VAT is not offered it', (tester) async {
    await openSalesTaxPage(
      tester,
      country: 'FR',
      currency: 'EUR',
      sales: FakeSalesTaxRepository(),
    );
    expect(find.byKey(button), findsNothing);
  });
}
