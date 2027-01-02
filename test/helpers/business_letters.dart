// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The letters a business writes to a customer or a supplier, each opened the way
// its page opens it, so that a test can look at one and print it. The business
// is French and writes in French; the person at the screen reads English.
import 'dart:async';
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/share/file_sharer.dart';
import 'package:deskilo/features/money/domain/customer_statement.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/goods_delivery.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/customer_statement_period_print.dart';
import 'package:deskilo/features/money/presentation/customer_statement_print.dart';
import 'package:deskilo/features/money/presentation/delivery_note_print.dart';
import 'package:deskilo/features/money/presentation/order_print.dart';
import 'package:deskilo/features/money/presentation/purchase_order_print.dart';
import 'package:deskilo/features/money/presentation/quote_print.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'mock_providers.dart';
import 'pdf_text.dart';
import 'pump_app.dart';
import 'real_async.dart';

/// One letter: the prefix of the keys of its sheet, and what opens it.
typedef BusinessLetter = ({String prefix, Future<void> Function(BuildContext context, WidgetRef ref) open});

const _line = StandaloneLine(
  description: 'Tablier en lin', quantity: '12', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '24',
);

/// What the business ordered from a supplier.
final _purchaseOrder = PurchaseOrder(
  id: 'po-1', reference: '2026-0001', supplierId: 's-1', supplierName: 'Tisserand', state: PurchaseOrderState.sent,
  currency: 'EUR', revision: 1,
  lines: [
    PurchaseOrderLine(lineNo: 1, description: 'Tablier en lin', quantity: 12, unitPriceCents: 2400),
  ],
);

/// The letters by the kind of their report.
final businessLetters = <String, BusinessLetter>{
  'quote': (
    prefix: 'quote-print',
    open: (context, ref) async {
      final quotes = FakeCustomerQuoteRepository(clock: () => DateTime(2026, 11, 21))
        ..seedSent('ws-1', subjectId: 'c-1', lines: const [_line],
            issuedOn: DateTime(2026, 11, 16), validUntil: DateTime(2026, 12, 16));
      final quote = await quotes.quote('ws-1', 'quote-1');
      if (context.mounted) await QuotePrint(context, ref).show(workspaceId: 'ws-1', quote: quote);
    },
  ),
  'order': (
    prefix: 'order-print',
    open: (context, ref) async {
      final orders = FakeCustomerOrderRepository(clock: () => DateTime(2026, 11, 21))
        ..seedConfirmed('ws-1', subjectId: 'c-1', lines: const [_line], orderedOn: DateTime(2026, 11, 16));
      final order = await orders.orderById('ws-1', 'order-1');
      if (context.mounted) await OrderPrint(context, ref).show(workspaceId: 'ws-1', order: order);
    },
  ),
  'delivery_note': (
    prefix: 'delivery-note-print',
    open: (context, ref) {
      final delivery = GoodsDelivery(
          id: 'd1', deliveredAt: DateTime(2026, 11, 20), lines: {'l1': ExactQuantity.parse('12')});
      return DeliveryNotePrint(context, ref).show(
        delivery: delivery,
        goods: (
          lines: [(lineId: 'l1', label: 'Tablier en lin', quantity: ExactQuantity.parse('20'))],
          customerCodes: const {},
        ),
        deliveries: [delivery],
        source: 'BC-0001',
        customer: (name: 'Atelier Lumi', address: '3 rue des Arts'),
      );
    },
  ),
  'purchase_order': (
    prefix: 'purchase-order-print',
    open: (context, ref) => PurchaseOrderPrint(context, ref).show(
      workspaceId: 'ws-1',
      order: _purchaseOrder,
      letterhead: (name: 'Atelier du Port', data: const {}),
    ),
  ),
  'customer_statement': (
    prefix: 'customer-statement',
    open: (context, ref) => CustomerStatementPrint(context, ref).show(workspaceId: 'ws-1', customerId: 'c-1'),
  ),
  'customer_statement_period': (
    prefix: 'customer-statement-period',
    open: (context, ref) => CustomerStatementPeriodPrint(context, ref).printPeriod(
      workspaceId: 'ws-1', customerId: 'c-1', from: DateTime(2026, 9), to: DateTime(2026, 11, 30)),
  ),
};

/// The server's answer about what the customer still owes: one invoice.
class _Statements implements CustomerStatementReader {
  @override
  Future<CustomerStatement> read(String workspaceId, String memberId, DateTime asOf) async => CustomerStatement(
    memberId: memberId,
    asOf: asOf,
    currencies: [
      StatementCurrency(
        currency: 'EUR', stillDueCents: 6000, unappliedCents: 0, balanceCents: 6000,
        lines: [
          StatementLine(
            invoiceId: 'i1', number: 'F-2026-1', totalCents: 6000, stillDueCents: 6000,
            state: StatementLineState.open, issuedAt: DateTime(2026, 9, 2),
          ),
        ],
      ),
    ],
  );

  @override
  Future<CustomerStatementPeriod> period(String workspaceId, String memberId, DateTime from, DateTime to) async =>
      CustomerStatementPeriod(memberId: memberId, from: from, to: to,
          currencies: const [PeriodCurrency(currency: 'EUR', openingCents: 0, closingCents: 6000)]);
}

/// The invoice that tells in which language the customer is written to.
final _invoice = Invoice(
  id: 'i1', workspaceId: 'ws-1', memberId: 'c-1', number: 'F-2026-1', issuedAt: DateTime(2026, 9, 2),
  title: '2026-09', period: '2026-09',
  lines: const [InvoiceLine(kind: 'adjustment', label: 'Bureau', amountCents: 6000)],
  totalCents: 6000, currency: 'EUR', memberName: 'Atelier Lumi', memberAddress: '3 rue des Arts, 34120 Pezenas',
  workspaceName: 'Atelier du Port', workspaceAddress: '2 Place du Marche, 34120 Pezenas', issuerName: 'Flo',
  signature: 'f' * 64, documentLanguage: 'fr', formatLocale: 'fr',
);

/// The French business; [standard] switches the standard letter on, and
/// [paper] is the paper it chose for its letters.
Workspace letterBusiness({bool standard = false, bool development = false, String? paper, Map<String, dynamic> payment = const {}}) => Workspace(
  paymentInstructions: payment,
  id: 'ws-1', name: 'Atelier du Port', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris',
  inviteCode: '', defaultLocale: 'fr', environment: development ? 'dev' : 'prod', paper: paper,
  featureFlags: {
    'invoicePdfTemplate': true, 'reportDesigner': true, 'invoicing': true, 'reportLayouts': true,
    'letterStandard': standard, 'dunning': true,
  },
);

/// An empty page of a business that designed [template] and uploaded
/// [pictures], and what it hands to the person's other apps. It issued one
/// invoice unless [invoiced] says otherwise, or [invoices] are its invoices; [payment] is the account it is paid into.
Future<({BuildContext context, WidgetRef ref, List<({List<int> bytes, String name})> shared})> pumpLetterBusiness(
  WidgetTester tester, {
  InvoicePdfTemplate template = InvoicePdfTemplate.empty,
  bool standard = false,
  bool development = false,
  bool invoiced = true,
  List<Invoice>? invoices,
  Map<String, dynamic> payment = const {},
  String? paper,
  Map<String, Uint8List> pictures = const {},
  List<Override> overrides = const [],
}) async {
  final shared = <({List<int> bytes, String name})>[];
  late (BuildContext, WidgetRef) page;
  await pumpApp(
    tester,
    Scaffold(body: Consumer(builder: (context, ref, _) {
      page = (context, ref);
      // held as every page of the workspace holds it, so a document can ask for it
      ref.watch(readyWorkspaceContextProvider);
      return const SizedBox();
    })),
    size: const Size(900, 1600),
    overrides: [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
        fileSharer: ({required bytes, required fileName, required mimeType, text}) async {
          shared.add((bytes: bytes, name: fileName));
          return FileShareOutcome.sent;
        },
      ),
      currentWorkspaceProvider.overrideWith(
          (ref) async => letterBusiness(standard: standard, development: development, paper: paper, payment: payment)),
      invoicePdfTemplateProvider.overrideWith((ref) async => template),
      invoicesProvider.overrideWith((ref) async => invoices ?? [if (invoiced) _invoice]),
      invoiceMatchesProvider.overrideWith((ref) async => const <String, InvoiceMatch>{}),
      dunningRulesProvider.overrideWith((ref) async => const DunningRules()),
      purchaseOrdersAsSentProvider.overrideWith((ref, workspaceId) async => [_purchaseOrder]),
      suppliersProvider.overrideWith((ref, workspaceId) async => const []),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      customerStatementReaderProvider.overrideWithValue(_Statements()),
      reportImagesProvider.overrideWith((ref) async => [...pictures.keys]),
      reportImageBytesProvider.overrideWith((ref, name) async => pictures[name]),
      ...overrides,
    ],
  );
  await tester.pumpAndSettle();
  final (context, ref) = page;
  await ref.read(currentWorkspaceProvider.future);
  await ref.read(invoicePdfTemplateProvider.future);
  if (!context.mounted) throw StateError('the page is gone');
  return (context: context, ref: ref, shared: shared);
}

/// Opens the sheet of the letter [kind] on the page of [pumpLetterBusiness],
/// and answers what the sheet hands to the person's other apps.
Future<List<({List<int> bytes, String name})>> openBusinessLetter(
  WidgetTester tester,
  String kind, {
  InvoicePdfTemplate template = InvoicePdfTemplate.empty,
  bool standard = false,
  bool development = false,
  Map<String, Uint8List> pictures = const {},
  List<Override> overrides = const [],
}) async {
  final (:context, :ref, :shared) = await pumpLetterBusiness(tester,
      template: template, standard: standard, development: development, pictures: pictures, overrides: overrides);
  if (!context.mounted) throw StateError('the page is gone');
  final letter = businessLetters[kind]!;
  Object? failed;
  unawaited(letter.open(context, ref).onError<Object>((e, _) => failed = e));
  // what it reads is answered over several turns, none of which asks for a frame
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(find.byKey(ValueKey('${letter.prefix}-share')), findsOneWidget, reason: '$kind opens its sheet: ${failed ?? tester.widgetList<Text>(find.byType(Text)).map((t) => t.data)}');
  return shared;
}

/// The text of the file the open sheet of the letter [kind] hands out, page by
/// page; [shared] is what [openBusinessLetter] answered.
Future<String> shareBusinessLetter(
  WidgetTester tester,
  String kind,
  List<({List<int> bytes, String name})> shared,
) async {
  await tester.tap(find.byKey(ValueKey('${businessLetters[kind]!.prefix}-share')));
  await untilRealAndPumped(tester, () => shared.isNotEmpty, what: 'the file of the $kind');
  await tester.pumpAndSettle();
  return pdfPageLines(Uint8List.fromList(shared.single.bytes)).join('\n');
}
