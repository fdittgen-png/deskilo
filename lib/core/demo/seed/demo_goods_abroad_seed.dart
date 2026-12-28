// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reference business sells mugs to a company in Germany: an order that is invoiced without VAT, of which one of the two
// transport papers is still missing, and a quote that does not say yet who sends the goods. Every name and number is invented.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../../../features/money/application/jurisdiction/installed_vat_filings.dart' show eReportingCountry;
import '../../../features/money/domain/vies_check.dart';
import '../../time/calendar_days.dart';
import '../data/demo_document_handover.dart' show DemoDocumentHandover;
import '../data/demo_money.dart';
import '../data/demo_orders_domain.dart';
import '../data/fake_billing_customers.dart';
import '../data/fake_customer_orders.dart';
import '../data/fake_customer_quotes.dart';
import '../data/money/demo_vies_repository.dart' show DemoViesChecks;
import '../data/money/standalone/demo_standalone_rules.dart' show demoVatTotalsOf;
import '../data/quotes/demo_frozen_line.dart' show demoFrozenLine;
import '../data/quotes/demo_quotes_domain.dart' show QuoteHeader;
import '../demo_names.dart';
import '../demo_space_ids.dart';
import 'demo_billing_customer_seed.dart' show demoAbroadCustomer;
import 'demo_frozen_capacity.dart';
import 'demo_frozen_tax_rules.dart';
import 'demo_people_seed.dart';

/// How many days ago the mugs were ordered, and how many days ago they left and were invoiced.
const _orderedDaysAgo = 10, _invoicedDaysAgo = 4;

/// The mugs the customer in Germany ordered: 100 at EUR 9.50 come to EUR 950.00, which stays EUR 950.00 without VAT. They left
/// before the visit, so the stock the Demo opens with is what is there without them.
StandaloneLine get _mugs => StandaloneLine(
  lineId: 'demo-line-mugs-abroad', description: DemoNames.of(DemoName.mugs), quantity: '100', unitCode: 'piece',
  unitLabel: 'pc', unEceCode: 'C62', unitPrice: '9.50', supply: 'goods', itemId: 'demo-item-mugs', //
);

/// The day the mugs left and were invoiced, for a visit on [now].
DateTime _invoicedOn(DateTime now) => addCalendarDays(DateTime(now.year, now.month, now.day), -_invoicedDaysAgo);

/// The number of the invoice of the mugs: the next one after the goods the business invoiced last month.
String demoAbroadInvoiceNumber(DateTime now) => 'G-${_invoicedOn(now).year}-0002';

/// The id of the invoice of the mugs, as its order names it.
String demoAbroadInvoiceId(DateTime now) => 'invoice-${demoAbroadInvoiceNumber(now)}';

/// The checks of VAT numbers the Demo starts with: that of the customer in Germany was valid on the day of its invoice.
DemoViesChecks demoStartingViesChecks(DateTime now) {
  final vatId = demoAbroadCustomer.draft.vatId, on = _invoicedOn(now);
  return DemoViesChecks()
    ..keep(demoAbroadCustomer.subjectId, ViesCheck(
      vatId: vatId, status: ViesStatus.valid, consultation: 'DEMO-$vatId-${isoDay(on).replaceAll('-', '')}', checkedAt: on, //
    ));
}

/// Puts the invoice of the mugs into [money], with the way of its goods frozen on its line as an issue freezes it, and the
/// paper of the carrier. The second paper is missing, and nothing is paid yet.
void seedDemoGoodsAbroadInvoice(DemoMoney money, DateTime now) {
  final on = _invoicedOn(now), day = isoDay(on), buyer = demoAbroadCustomer.draft;
  final frozen = demoFrozenLine(_mugs, vatPercent: 0, currency: 'EUR', category: uncl5305UnionGoods);
  final commercial = (frozen['commercial']! as Map).cast<String, Object?>();
  final lines = [
    invoiceLineFromSnapshot({
      ...frozen,
      'kind': 'goods',
      'commercial': {
        ...commercial,
        'tax_facts': {
          'free_of_vat': {
            'kind': 'union', 'from': eReportingCountry, 'to': buyer.countryCode, 'sender': GoodsSender.carrierBusiness.wire,
            'delivered_on': day, 'day': day, //
          },
        },
      },
    }),
  ];
  final id = demoAbroadInvoiceId(now);
  money.invoices.add(Invoice(
    id: id,
    workspaceId: demoFirstSpaceId,
    memberId: demoAbroadCustomer.subjectId,
    number: demoAbroadInvoiceNumber(now),
    issuedAt: on,
    title: day,
    lines: lines,
    totalCents: lines.single.amountCents,
    vatTotals: demoVatTotalsOf(lines),
    currency: 'EUR',
    memberName: buyer.company,
    memberAddress: '${buyer.street}, ${buyer.postalCode} ${buyer.city}',
    workspaceName: demoSpaceName,
    workspaceAddress: demoSpaceAddress,
    issuerName: 'Ada Lindqvist',
    signature: 'demo',
    source: 'standalone',
    buyerParty: InvoiceParty(
      name: buyer.company, street: buyer.street, postalCode: buyer.postalCode, city: buyer.city, country: buyer.countryCode,
      vatId: buyer.vatId, //
    ),
    legalSnapshot: {
      ...demoFrozenCapacity('business', country: buyer.countryCode),
      ...demoFrozenTaxRules(eReportingCountry, on),
    },
    dueOn: addCalendarDays(on, 30),
    maturityBasis: 'document_term',
  ));
  money.standaloneInvoiceCommands.proofs.seed(id, GoodsProofRecord(
    id: 'demo-proof-carrier', to: buyer.countryCode, kind: GoodsProofKind.transport, issuer: 'Beispiel Fracht GmbH',
    reference: 'CMR-0001', paperOn: on, note: '', by: 'Ada Lindqvist', on: on, //
  ));
}

/// Takes the order of the mugs into [orders]: sent with a carrier the business ordered to the customer's own address as [rules] take it,
/// delivered and invoiced.
void seedDemoGoodsAbroadOrder(FakeCustomerOrderRepository orders, DemoDocumentHandover rules, DateTime now) {
  final ordered = addCalendarDays(DateTime(now.year, now.month, now.day), -_orderedDaysAgo);
  orders
    ..seedConfirmed(
      demoFirstSpaceId,
      subjectId: demoAbroadCustomer.subjectId,
      lines: [_mugs],
      orderedOn: ordered,
      extras: (requestedOn: _invoicedOn(now), buyerReference: '', notes: ''),
    )
    ..seedDeliveredLast(demoFirstSpaceId, rules, sender: GoodsSender.carrierBusiness)
    ..seedInvoicedLast(demoFirstSpaceId, demoAbroadInvoiceNumber(now))
    ..markDelivered(orders.lastSeeded(demoFirstSpaceId).id)
    ..seedConfirmedAtLast(demoFirstSpaceId, ordered);
}

/// The [quotes] with a draft of forty more mugs for the same customer, whose address [customers] knows. It does not say who
/// sends them, so the draft asks for it.
FakeCustomerQuoteRepository seedDemoGoodsAbroadQuote(
  FakeCustomerQuoteRepository quotes,
  FakeBillingCustomerRepository customers,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  quotes.seedDraft(
    demoFirstSpaceId,
    subjectId: demoAbroadCustomer.subjectId,
    lines: [_mugs.copyWith(quantity: '40').withLineId('demo-line-mugs-offered')],
    issuedOn: today,
    validUntil: addCalendarDays(today, 30),
  );
  quotes.of(demoFirstSpaceId).last.revisions.last.header = QuoteHeader.fromJson({
    DocumentHandover.modeKey: DeliveryMode.delivered.wire,
    DocumentHandover.addressesKey: ?customers.documentAddresses(demoFirstSpaceId, demoAbroadCustomer.subjectId).addresses,
  });
  return quotes;
}
