// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever prepares the sales tax return of a US business is told which sales at the till are not in it: on the page and in the
// file, by number and sum and with the reason; and that they could not be counted, where they could not.
import 'dart:convert';

import 'package:deskilo/core/demo/data/sales_tax_repository.dart';
import 'package:deskilo/core/demo/data/till/demo_till_sales_left_out.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/sales_tax_return.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'sales_tax_page.dart';
import 'till_in_returns_fake.dart';

const _button = ValueKey('sales-tax-worksheet-csv');
const _said = ValueKey('till-sales-left-out');
const _unread = ValueKey('till-sales-left-out-unread');
const _header = 'period_start,period_end,state,line,level,jurisdiction,rate_percent,sales,tax,invoices\r\n';

/// Why the return holds none of them.
const _reason =
    'The sales tax return holds nothing of the till: a receipt does not say for which state and which tax authority its tax is.';

/// A receipt of the till on [day].
CounterBookReceipt _receipt(String kind, int minor, DateTime day) => CounterBookReceipt(
  id: '$kind-$minor',
  kind: kind,
  state: 'finalized',
  currency: 'USD',
  totalMinor: minor,
  taxMinor: 0,
  revision: 1,
  lines: const [],
  tenders: const [],
  finalizedAt: day,
);

/// A till that sold for 60.00 and 25.00, took 25.00 back to write an invoice for it, and was paid that invoice; nothing of it is
/// left out of a VAT return, so only the count beside the documents may answer.
class _Till implements TillSalesCounts {
  _Till({this.sold = true});

  /// Whether it sold anything.
  final bool sold;

  /// While true, nobody can count.
  bool fails = false;

  /// The periods the documents were asked about.
  final asked = <TillSalesPeriod>[];

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async => const [];

  @override
  TillSalesLeftOutReader get ofBooks => this;

  @override
  TillSalesLeftOutReader get ofDocuments => _OfDocuments(this);

  @override
  TillInReturnsReader get inReturns => FakeTillInReturns();

  @override
  TillVatDaysReader get byDay => FakeTillVatDays();
}

/// The count of [till] beside the documents, by the rule of the Demo and the server.
class _OfDocuments implements TillSalesLeftOutReader {
  const _OfDocuments(this.till);

  final _Till till;

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async {
    till.asked.add(period);
    if (till.fails) throw StateError('no connection');
    return DemoTillSalesLeftOut(
      receipts: (_) async => [
        if (till.sold) ...[
          _receipt('sale', 6000, period.from),
          _receipt('sale', 2500, period.from),
          _receipt('correction', 2500, period.to),
          _receipt('payment', 2500, period.to),
        ],
      ],
      siteOfTill: (_, _) async => null,
      defaultSite: () async => null,
      dayOf: (at) => at,
    ).read(period);
  }
}

/// The return of a period with one invoice: the one written for the sale that was taken back.
FakeSalesTaxRepository _oneInvoice() => FakeSalesTaxRepository()
  ..rows.add(
    const SalesTaxReturnRow(state: 'NY', line: SalesTaxLine.taxable, baseCents: 2296, taxCents: 204, invoiceCount: 1),
  );

void main() {
  late TaxReferenceSet previous;
  setUp(() {
    previous = ActiveTaxReference.current;
    ActiveTaxReference.install(withUsGate(previous));
  });
  tearDown(() => ActiveTaxReference.install(previous));

  /// Presses the button of the worksheet.
  Future<void> save(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(_button));
    await tester.tap(find.byKey(_button));
    await tester.pumpAndSettle();
  }

  /// The row of the invoice in the file for the period [till] was asked about.
  String row(_Till till) {
    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    return '${day(till.asked.first.from)},${day(till.asked.first.to)},"NY",taxable,,,,22.96,2.04,1\r\n';
  }

  testWidgets('the page and the file name the sales and the correction with number, sum and reason, not the invoice', (tester) async {
    final till = _Till();
    final saved = await openSalesTaxPage(tester, country: 'US', currency: 'USD', sales: _oneInvoice(), till: till);
    expect(find.byKey(_said), findsOneWidget);
    Finder said(String text) => find.descendant(of: find.byKey(_said), matching: find.textContaining(text));
    expect(said('2 sales at the till'), findsOneWidget);
    expect(said('85.00'), findsOneWidget);
    expect(said('1 correction at the till'), findsOneWidget);
    expect(said(_reason), findsOneWidget);

    await save(tester);
    final file = utf8.decode(saved.single.bytes);
    expect(file, startsWith('$_header${row(till)}"# 2 sales at the till'));
    expect(file, allOf(contains('85.00'), contains('1 correction at the till, which took back'), contains('25.00')));
    expect(file, endsWith('"# $_reason"\r\n'));
    expect(till.asked.toSet(), hasLength(1), reason: 'the page and the file ask about the period of the return');
  });

  testWidgets('the way to the receipts is there where the business has day reports, and opens them', (tester) async {
    await openSalesTaxPage(
      tester,
      country: 'US',
      currency: 'USD',
      sales: _oneInvoice(),
      till: _Till(),
      features: {for (final f in [WorkspaceFeature.counterTillSessions, ...requirementChain(WorkspaceFeature.counterTillSessions)]) f.dbKey: true},
    );
    const days = ValueKey('till-sales-left-out-days');
    await tester.ensureVisible(find.byKey(days));
    await tester.tap(find.byKey(days));
    await tester.pumpAndSettle();
    expect(GoRouter.of(tester.element(find.byType(Scaffold).last)).state.uri.path, '/till/day');
  });

  testWidgets('a count that fails is said on the page and in the file, and trying again counts', (tester) async {
    final till = _Till()..fails = true;
    final saved = await openSalesTaxPage(tester, country: 'US', currency: 'USD', sales: _oneInvoice(), till: till);
    expect(find.byKey(_unread), findsOneWidget);
    expect(find.byKey(_button), findsOneWidget, reason: 'the return is there all the same');
    await save(tester);
    expect(
      utf8.decode(saved.single.bytes),
      '$_header${row(till)}"# The sales at the till could not be read, so how many are missing in here is not known."\r\n',
    );

    till.fails = false;
    await tester.ensureVisible(find.byKey(const ValueKey('till-sales-left-out-retry')));
    await tester.tap(find.byKey(const ValueKey('till-sales-left-out-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(_unread), findsNothing);
    expect(find.textContaining('2 sales at the till'), findsOneWidget);
    await save(tester);
    expect(utf8.decode(saved.last.bytes), contains('# 2 sales at the till'));
  });

  testWidgets('without a sale at the till the page says nothing more and the file is what it was, to the byte', (tester) async {
    final till = _Till(sold: false);
    final saved = await openSalesTaxPage(tester, country: 'US', currency: 'USD', sales: _oneInvoice(), till: till);
    expect(till.asked, isNotEmpty);
    expect(find.byKey(_said), findsNothing);
    expect(find.textContaining(_reason), findsNothing);
    await save(tester);
    expect(saved.single.bytes, utf8.encode('$_header${row(till)}'));
  });

  testWidgets('a period without an invoice saves no file and names what the till sold beside it', (tester) async {
    final saved = await openSalesTaxPage(tester, country: 'US', currency: 'USD', sales: FakeSalesTaxRepository(), till: _Till());
    await save(tester);
    expect(saved, isEmpty);
    expect(find.textContaining(RegExp(r'No sales-tax invoice was issued in this period\..*2 sales at the till', dotAll: true)), findsOneWidget);
  });

  testWidgets('a business under VAT is asked and told as before, without the reason of the sales tax return', (tester) async {
    final till = _Till();
    await openSalesTaxPage(tester, country: 'FR', currency: 'EUR', sales: FakeSalesTaxRepository(), till: till);
    expect(till.asked, isEmpty);
    expect(find.byKey(_said), findsNothing);
  });

  testWidgets('a business that charges no VAT reaches its return: the chosen period, what is left out, and the file', (tester) async {
    final till = _Till();
    final saved = await openSalesTaxPage(tester, country: 'US', currency: 'USD', sales: _oneInvoice(), till: till, regime: 'not_subject');
    expect(find.byKey(const ValueKey('vat-decl-regime-gate')), findsNothing);
    expect(find.byKey(const ValueKey('vat-decl-generate')), findsNothing, reason: 'it declares no VAT');
    expect(find.descendant(of: find.byKey(_said), matching: find.textContaining(_reason)), findsOneWidget);
    final first = till.asked.last;

    await tester.tap(find.byKey(const ValueKey('sales-tax-period')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(till.asked.last.from.isBefore(first.from), isTrue, reason: 'the period before is asked about');
    await save(tester);
    expect(saved.single.name, 'sales-tax-worksheet-${till.asked.last.from.toIso8601String().substring(0, 10)}.csv');
    expect(utf8.decode(saved.single.bytes), endsWith('"# $_reason"\r\n'));
  });

  testWidgets('a business that charges neither VAT nor sales tax is told as before', (tester) async {
    await openSalesTaxPage(tester, country: 'FR', currency: 'EUR', sales: FakeSalesTaxRepository(), till: _Till(), regime: 'not_subject');
    expect(find.byKey(const ValueKey('vat-decl-regime-gate')), findsOneWidget);
    expect(find.byKey(_button), findsNothing);
  });

  testWidgets('at 360 with double text nothing runs over', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openSalesTaxPage(tester, country: 'US', currency: 'USD', sales: _oneInvoice(), till: _Till(), width: 360);
    await tester.scrollUntilVisible(find.byKey(_button), 200, scrollable: find.byType(Scrollable).last);
    expect(tester.takeException(), isNull);
  });
}
