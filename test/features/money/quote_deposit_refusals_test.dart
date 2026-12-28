// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why the rest of a quote cannot be invoiced yet because of its deposit, said on the sheet that invoices it, with the ways
// out: the payment is recorded, or the deposit invoice is cancelled with a credit note.
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/state/settled_value.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/previewed_document.dart';
import 'package:deskilo/features/money/presentation/quotes/quote_text.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/presentation/standalone/invoice_from_document_sheet.dart';
import 'package:deskilo/features/money/presentation/standalone/invoiced_goods.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart' show WorkspacePermission;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'quote_deposit_kit.dart';

/// The part of the quote's sheet that says why the deposit holds the invoice up.
const _hold = 'quote-convert-deposit-hold';
const _record = 'quote-convert-deposit-record';
const _credit = 'quote-convert-deposit-credit';

/// Opens the sheet of the quote and checks the invoice of the rest.
Future<void> _check(WidgetTester tester, DepositBusiness business, {double width = 390}) async {
  await business.show(tester, CustomerQuoteScreen(quoteId: business.quote.id), width);
  await tapDeposit(tester, 'quote-convert');
  await tapDeposit(tester, 'quote-convert-check');
}

/// Opens the sheet over a server that names [missing] on the check, or answers the issue with [refusal]; [deposit] stands
/// on the quote, by default the one the Demo has; not [named], the check says none, as for an order without a quote.
Future<void> _showSheet(
  WidgetTester tester,
  DepositBusiness business, {
  List<String> missing = const [],
  bool rateChanged = false,
  bool named = true,
  QuoteRefusal? refusal,
  QuoteDeposit? deposit,
}) async {
  final quote = business.quote;
  final prep = QuoteConversionPrep(
    draftRevision: 1,
    missing: missing,
    acceptedTotalCents: 373680,
    wouldBeTotalCents: null,
    currency: 'EUR',
    contextChanged: false,
    reviewDigest: '',
    deposit: named ? deposit ?? (missing.isEmpty ? null : quote.deposit) : null,
    depositRateChanged: rateChanged,
  );
  await business.show(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open'),
          onPressed: () => showInvoiceFromDocument(
            context,
            InvoiceFromDocument(
              keys: 'quote-convert',
              documentId: quote.id,
              terms: (workspaceId: depositHome, profileId: null, memberId: quote.subjectId),
              goods: goodsOfQuote(workspaceId: depositHome, quoteId: quote.id, subjectId: quote.subjectId),
              words: (l10n) => InvoiceFromDocumentWords(
                title: l10n.quoteDepositInvoiceRest,
                intro: '',
                agreed: (amount) => amount,
                differs: '',
                unreached: l10n.quoteUnreached,
              ),
              prepare: (_, _, _) async => CommandDone(prep),
              issue: (_, _, _) async => CommandRefused(Refusal(cause: refusal)),
              look: (_, unknown) async => unknown,
              documentOf: (prep) => PreviewedDocument(missing: prep.missing),
              refusalText: (l10n, cause) => cause is QuoteRefusal ? quoteRefusalText(l10n, cause) : null,
              deposit: (ref) => ref
                  .watch(customerQuoteProvider((workspaceId: depositHome, quoteId: quote.id)))
                  .settled
                  ?.deposit,
              settled: (_) {},
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
    390,
  );
  await tapDeposit(tester, 'open');
}

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('an unpaid deposit is named, its payment recorded there, and the rest can be issued ($width)', (tester) async {
      final business = await DepositBusiness.open(tester);
      final asked = await business.askUnpaid(tester, const DepositAmount(50000));
      await _check(tester, business, width: width);
      expect(inDeposit(_hold, asked.number), findsOneWidget);
      expect(inDeposit(_hold, '500.00'), findsOneWidget);
      expect(find.textContaining('deposit_unpaid'), findsNothing);
      expect(find.byKey(const ValueKey(_credit)), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tapDeposit(tester, _record);
      await tapDeposit(tester, 'invoice-payment-save');
      expect(find.byKey(const ValueKey(_hold)), findsNothing);
      expect(inDeposit('quote-convert-document', asked.number), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the deposit invoice is cancelled with a credit note, and the whole is invoiced', (tester) async {
    final business = await DepositBusiness.open(tester);
    final asked = await business.askUnpaid(tester, const DepositAmount(50000));
    await _check(tester, business);
    await tapDeposit(tester, _credit);
    await tapDeposit(tester, 'invoice-credit-reason');
    await tapDeposit(tester, 'invoice-credit-reason-price_agreed_later');
    await tapDeposit(tester, 'invoice-credit-check');
    await tapDeposit(tester, 'invoice-credit-submit');
    expect(find.byKey(const ValueKey(_hold)), findsNothing);
    expect(inDeposit('quote-convert-document', asked.number), findsNothing);
    expect(inDeposit('quote-convert-document', '3,736.80'), findsWidgets);
  });

  testWidgets('a payment that waits for approval is said, and is not recorded again', (tester) async {
    final business = await DepositBusiness.open(tester);
    final asked = await business.askUnpaid(tester, const DepositAmount(50000));
    await business.pay(tester, asked, 50000, waits: true);
    await _check(tester, business);
    expect(inDeposit(_hold, 'waits for approval'), findsOneWidget);
    expect(inDeposit(_hold, asked.number), findsOneWidget);
    expect(find.byKey(const ValueKey(_record)), findsNothing);
    expect(find.byKey(const ValueKey(_credit)), findsOneWidget);
  });

  testWidgets('a deposit paid in part says what is still due', (tester) async {
    final business = await DepositBusiness.open(tester);
    final asked = await business.askUnpaid(tester, const DepositAmount(50000));
    await business.pay(tester, asked, 20000);
    await _check(tester, business);
    expect(inDeposit(_hold, '300.00'), findsOneWidget);
    expect(find.byKey(const ValueKey(_record)), findsOneWidget);
  });

  testWidgets('a deposit above what is left is said with what to do, and a changed VAT rate without advice to credit it', (tester) async {
    final business = await DepositBusiness.open(tester);
    await _showSheet(tester, business, missing: ['deposit_exceeds']);
    await tapDeposit(tester, 'quote-convert-check');
    expect(inDeposit(_hold, 'the rest would be below zero'), findsOneWidget);
    expect(inDeposit(_hold, business.quote.deposit!.number), findsOneWidget);
    expect(find.byKey(const ValueKey(_record)), findsNothing);
    expect(find.byKey(const ValueKey(_credit)), findsOneWidget);

    // the same refusal after a change of the VAT rate: for a quote, and for an order without one, whose deposit is not named
    for (final named in const [true, false]) {
      await _showSheet(tester, business, missing: ['deposit_exceeds'], rateChanged: true, named: named);
      await tapDeposit(tester, 'quote-convert-check');
      expect(find.textContaining('The VAT rate of this sale has changed, and the deposit invoice has the earlier rate'), findsOneWidget);
      expect(find.textContaining('below zero'), findsNothing);
      expect(find.textContaining('higher than what there is to invoice'), findsNothing);
      expect(find.byKey(const ValueKey(_hold)), findsNothing);
      expect(find.byKey(const ValueKey(_credit)), findsNothing);
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('quote-convert-issue'))).onPressed, isNull);
    }
  });

  testWidgets('an issue refused because the payment was taken back says the deposit as it stands now', (tester) async {
    final business = await DepositBusiness.open(tester);
    final asked = await business.askUnpaid(tester, const DepositAmount(50000));
    await _showSheet(tester, business, refusal: const QuoteRefusal(QuoteRefusalKind.incomplete, missing: ['deposit_unpaid']));
    await tapDeposit(tester, 'quote-convert-check');
    expect(find.byKey(const ValueKey(_hold)), findsNothing);
    await tapDeposit(tester, 'quote-convert-issue');
    expect(inDeposit(_hold, asked.number), findsOneWidget);
    expect(inDeposit(_hold, '500.00'), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-convert-said')), findsNothing);
  });

  testWidgets('without the right to issue invoices the sentence stands without a way', (tester) async {
    final business = await DepositBusiness.open(tester, permissions: const {WorkspacePermission.viewFinances});
    final asked = await business.askUnpaid(tester, const DepositAmount(50000));
    await _showSheet(tester, business, missing: ['deposit_unpaid'], deposit: asked);
    await tapDeposit(tester, 'quote-convert-check');
    expect(inDeposit(_hold, asked.number), findsOneWidget);
    expect(find.byKey(const ValueKey(_record)), findsNothing);
    expect(find.byKey(const ValueKey(_credit)), findsNothing);
  });

  testWidgets('the order of the quote says it as well', (tester) async {
    final business = await DepositBusiness.open(tester);
    final asked = await business.askUnpaid(tester, const DepositAmount(50000));
    final orderId = await business.orderOfQuote(tester);
    await business.show(tester, CustomerOrderScreen(orderId: orderId), 390);
    await tapDeposit(tester, 'order-invoice');
    await tapDeposit(tester, 'order-invoice-check');
    expect(inDeposit('order-invoice-deposit-hold', asked.number), findsOneWidget);
    expect(find.byKey(const ValueKey('order-invoice-deposit-record')), findsOneWidget);
  });
}
