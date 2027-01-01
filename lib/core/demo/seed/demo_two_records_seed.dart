// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Margaux Delorme, a customer of the Demo's reference business who bought her pass and booked a class at the desk. The example
// of joining two records starts with a second one of her, written for her invoices: her e-mail address is the same in both,
// so the forms say "Probably the same", and nothing speaks against joining the two. In every other Demo she stands once.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show yearMonth;
import 'package:meta/meta.dart' show visibleForTesting;

import '../../time/calendar_days.dart';
import '../data/demo_customers_domain.dart';
import '../data/demo_money.dart';
import '../demo_names.dart';
import '../demo_space_ids.dart';
import 'demo_frozen_capacity.dart';
import 'demo_people_seed.dart';

/// The second record, made for her invoices with her address: the one that stays when the two are joined.
@visibleForTesting
const demoTwiceCustomerId = 'demo-customer-delorme';

/// Her record, made at the desk with her telephone number: it holds the pass, the class and the invoice.
const demoTwiceAtDeskId = 'demo-customer-delorme-desk';

/// The invoice of the pass she bought at the desk.
@visibleForTesting
const demoTwiceInvoiceId = 'demo-invoice-delorme-pass';

/// How many days ago she bought the pass: long enough for the classes she used of it.
const demoTwiceBoughtDaysAgo = 35;

/// The days the reference business gives to pay, as its own terms say.
const _dueDays = 10;

/// The country of the reference business, where she lives.
const _country = 'FR';

/// Her record: made at the desk, where she bought her pass and booked a class.
const demoDelorme = BillingParty(
  subjectId: demoTwiceAtDeskId,
  revision: 1,
  capacity: 'consumer',
  draft: BillingPartyDraft(
    firstName: 'Margaux',
    lastName: 'Delorme',
    countryCode: _country,
    email: 'margaux.delorme@example.test',
    phone: '+33 6 12 34 56 78',
  ),
);

/// The second one, which the example of joining two records adds.
const demoDelormeAgain = BillingParty(
  subjectId: demoTwiceCustomerId,
  revision: 1,
  capacity: 'consumer',
  draft: BillingPartyDraft(
    firstName: 'Margaux',
    lastName: 'Delorme',
    street: '5 rue de la Foire',
    postalCode: '34120',
    city: 'Pézenas',
    countryCode: _country,
    email: 'Margaux.Delorme@example.test',
  ),
);

/// The invoice of her pass, paid in full on the day she bought it: no open amount of the business changes by it.
void seedDemoTwoRecordsInvoice(DemoMoney money, DateTime today) {
  final bought = DateTime(today.year, today.month, today.day - demoTwiceBoughtDaysAgo);
  final pass = demoStudioPasses.firstWhere((s) => s.id == demoStudioPassTenId);
  final name = DemoNames.of(DemoName.tenClassCard);
  const paymentId = 'demo-payment-delorme-pass';
  final buyer = demoDelorme.displayName;
  money.invoices.add(
    Invoice(
      id: demoTwiceInvoiceId,
      workspaceId: demoFirstSpaceId,
      memberId: demoTwiceAtDeskId,
      number: 'P-${bought.year}-0001',
      issuedAt: bought,
      title: name,
      lines: [InvoiceLine(label: name, amountCents: pass.priceCents)],
      totalCents: pass.priceCents,
      currency: 'EUR',
      memberName: buyer,
      memberAddress: '',
      workspaceName: demoSpaceName,
      workspaceAddress: demoSpaceAddress,
      issuerName: 'Ada Lindqvist',
      signature: 'demo',
      buyerParty: InvoiceParty(name: buyer, country: _country),
      legalSnapshot: demoFrozenCapacity('consumer'),
      dueOn: addCalendarDays(bought, _dueDays),
    ),
  );
  money.ledger.add(
    LedgerEntry(
      id: paymentId,
      memberId: demoTwiceAtDeskId,
      kind: LedgerKind.credit,
      category: LedgerCategory.payment,
      amountCents: pass.priceCents,
      description: 'Bank transfer',
      period: yearMonth(bought.year, bought.month),
      createdAt: bought,
      occurredOn: bought,
    ),
  );
  money
    ..usePayment(paymentId, pass.priceCents)
    ..invoiceMatchesStore[demoTwiceInvoiceId] = InvoiceMatch(
      invoiceId: demoTwiceInvoiceId,
      paidCents: pass.priceCents,
      resolution: 'exact',
      paymentLedgerId: paymentId,
      matchedAt: bought,
      byName: 'Ada Lindqvist',
    );
}
