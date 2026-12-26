// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A deposit invoice, and the final invoice that takes it off, on the credit note and on marking erroneous: what is
// refused, in words that name the other invoice, and what goes through instead.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/domain/deposit_refusal.dart';
import 'package:deskilo/features/money/domain/rental_invoiced_refusal_from_json.dart';
import 'package:deskilo/features/money/presentation/invoice_actions.dart';
import 'package:deskilo/features/money/presentation/invoicing/credit_note_words.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_credit_note_sheet.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'quote_deposit_kit.dart';

/// The two actions on [invoice] the tests press.
class _Actions extends ConsumerWidget {
  const _Actions(this.invoice, this.all);

  final Invoice invoice;
  final List<Invoice> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Column(
      children: [
        TextButton(
          key: const ValueKey('credit'),
          onPressed: () => InvoiceCreditNoteSheet(context, invoice, all).show(),
          child: const Text('credit'),
        ),
        TextButton(
          key: const ValueKey('void'),
          onPressed: () => voidInvoiceWithConfirm(context, ref, invoice),
          child: const Text('void'),
        ),
      ],
    ),
  );
}

/// Chooses a reason, which every credit note needs.
Future<void> _giveReason(WidgetTester tester) async {
  await tapDeposit(tester, 'invoice-credit-reason');
  await tapDeposit(tester, 'invoice-credit-reason-price_agreed_later');
}

/// The refusal of a void with [details], as the server sends it.
Refusal _void(String details) => Refusal(code: DkCode.dki04, details: details);

void main() {
  testWidgets('the deposit invoice is not credited while an invoice takes it off, which is named', (tester) async {
    final business = await DepositBusiness.open(tester);
    final rest = await business.invoiceRest(tester);
    await business.show(tester, _Actions(business.depositInvoice, business.money.invoices), 390);
    await tapDeposit(tester, 'credit');
    await tapDeposit(tester, 'invoice-credit-all');
    await _giveReason(tester);
    await tapDeposit(tester, 'invoice-credit-check');
    expect(find.textContaining('Invoice ${rest.number} takes this deposit off'), findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-credit-submit')), findsNothing);
  });

  testWidgets('the final invoice is credited together with the line that takes the deposit off', (tester) async {
    final business = await DepositBusiness.open(tester);
    final rest = await business.invoiceRest(tester);
    final agreed = rest.lines.firstWhere((l) => l.amountCents > 0).commercialLineId;
    await business.show(tester, _Actions(rest, business.money.invoices), 390);
    await tapDeposit(tester, 'credit');
    await tester.enterText(find.byKey(ValueKey('invoice-credit-qty-$agreed')), '1');
    await _giveReason(tester);
    await tapDeposit(tester, 'invoice-credit-check');
    expect(find.textContaining('This invoice takes a deposit off'), findsOneWidget);
    await tapDeposit(tester, 'invoice-credit-all');
    await tapDeposit(tester, 'invoice-credit-check');
    expect(find.byKey(const ValueKey('invoice-credit-submit')), findsOneWidget);
  });

  testWidgets('the deposit invoice is not marked erroneous while an invoice takes it off', (tester) async {
    final business = await DepositBusiness.open(tester);
    final rest = await business.invoiceRest(tester);
    await business.show(tester, _Actions(business.depositInvoice, business.money.invoices), 390);
    await tapDeposit(tester, 'void');
    await tapDeposit(tester, 'invoice-void-confirm');
    expect(find.textContaining('Credit invoice ${rest.number} first'), findsOneWidget);
    expect(business.depositInvoice.isVoided, isFalse);
  });

  testWidgets('only a deposit is read as one, and any other reason keeps its sentence', (tester) async {
    final business = await DepositBusiness.open(tester);
    final l10n = AppLocalizationsEn();
    final deposit = business.depositInvoice;
    final taken = _void('{"reason": "deposit_deducted", "number": "F-0044"}');
    expect(depositDeductedBy(taken), 'F-0044');
    expect(rentalInvoicedRefusalOf(taken), isNull);
    expect(invoiceVoidRefusalText(l10n, _void('{"reason": "credited"}'), deposit), l10n.invoiceVoidCredited);
    for (final other in ['{"reason": "something_new", "number": "F-1"}', '{"reason": "deposit_deducted"}', 'plain words', '']) {
      expect(invoiceVoidRefusalText(l10n, _void(other), deposit), isNull, reason: other);
    }
  });
}
