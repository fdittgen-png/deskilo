// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoices the Demo's linked businesses send each other. Kessler Conseil's invoice for Lindner Beratung waits in the inbox
// of the practice when the visitor comes; what the visitor sends from one business is in the inbox of the other in the same
// visit, by the server's rules (deliver_linked_invoice_v1).
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../../time/calendar_days.dart';
import '../data/einvoice_inbox_repository.dart';
import '../data/fake_billing_party_links.dart';
import '../data/fake_business_links.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart';
import '../demo_spaces.dart';
import 'demo_freelancer_seed.dart';
import 'demo_party_link_seed.dart';
import 'demo_practice_seed.dart' show demoPracticeSpace;
import 'demo_supplier_told_seed.dart';
import 'purchasing/demo_purchasing_domain.dart';

final _sent = Expando<Map<String, Map<String, LinkedInvoiceDelivery>>>('invoices sent to linked businesses');

/// The deliveries of invoices between the Demo's linked businesses: Kessler Conseil's invoice for Lindner Beratung went, and
/// what the visitor sends from the open business ([workspaceId]) goes at [now]. What was sent is kept for the visit, whoever
/// the visitor looks through.
FakeLinkedInvoices demoLinkedInvoices(
  DemoFixture fixture, {
  required String? Function() workspaceId,
  required DateTime Function() now,
}) => FakeLinkedInvoices(
  workspaceId: workspaceId,
  invoicesOf: (id) => fixture.space(DemoSpaceKey.of(id)).money.invoiceQueries.fetchInvoices(id),
  linksOf: demoBillingPartyLinks(fixture).linksOf,
  now: now,
  arrive: (invoice, link) async => _arrive(fixture, invoice, link.targetWorkspaceId),
  readBySeller: demoSupplierTold(fixture).readBySeller,
  delivered: _sent[fixture] ??= {
    demoFreelancerSpaceId: {
      for (final (id, daysAgo) in const [
        (demoLindnerInvoiceId, demoLindnerInvoiceDaysAgo),
        (demoLindnerRefusedInvoiceId, demoLindnerRefusedInvoiceDaysAgo),
      ])
        id: LinkedInvoiceDelivery(
          fixture.seededAt.subtract(Duration(days: daysAgo)),
          businessId: demoPracticeSpaceId,
          business: demoPracticeSpace().name,
        ),
    },
  },
);

/// Kessler Conseil's delivered invoices, as Kessler Conseil keeps them, in the [inbox] of the practice: one waits, one was
/// refused for its due date and came again as a file with the date that was agreed.
void seedDemoLindnerDelivery(DemoFixture fixture, FakeEInvoiceInboxRepository inbox) {
  final issued = fixture.space(DemoSpaceKey.freelancer).money.invoices;
  final supplier = demoPracticeKesslerSupplier();
  for (final id in const [demoLindnerInvoiceId, demoLindnerRefusedInvoiceId]) {
    inbox.deliver(_entryOf(fixture, issued.singleWhere((i) => i.id == id), supplier, inbox));
  }
  final refused = inbox.documents.first;
  inbox.documents.first = refused.copyWith(status: InboxStatus.rejected, rejectReason: demoLindnerRefusedReason);
  final agreed = addCalendarDays(DateTime.parse(refused.issueDate), demoLindnerAgreedDueIn);
  InboxDocument again([SameNumberAs? as]) => InboxDocument(
    id: 'demo-inbox-lindner-again',
    number: refused.number,
    issueDate: refused.issueDate,
    currency: refused.currency,
    supplierName: refused.supplierName,
    supplierId: refused.supplierId,
    supplierNumber: refused.supplierNumber,
    grossCents: refused.grossCents,
    netCents: refused.netCents,
    taxCents: refused.taxCents,
    dueDate: isoDay(agreed),
    status: InboxStatus.received,
    checkReasons: const [InboxCheck.sameNumber],
    sameNumberAs: as,
  );
  inbox.documents.insert(0, again(inbox.sameNumberAs(again())));
}

/// Hands [invoice] to the Demo business [buyer] and answers as the server does: nothing without a supplier linked there, or
/// where the business has its purchases switched off.
LinkedDeliveryState _arrive(DemoFixture fixture, Invoice invoice, String buyer) {
  final key = DemoSpaceKey.values.where((k) => k.id == buyer).firstOrNull;
  final buying = key == null ? null : fixture.stores.at(key).buying;
  final linked = demoPartyLinks(
    fixture,
    fixture.stores.at(DemoSpaceKey.home).buying.suppliers,
  ).supplierLinkedTo(buyer, invoice.workspaceId);
  final supplier = buying?.suppliers.suppliers.where((s) => s.id == linked).firstOrNull;
  if (buying == null || supplier == null) return LinkedDeliveryState.noLink;
  if (!demoRecordsPurchases(fixture, buyer)) return LinkedDeliveryState.noPurchases;
  final credited = invoice.creditOfInvoiceId;
  buying.inbox.deliver(
    _entryOf(fixture, invoice, supplier, buying.inbox),
    creditedEntry: credited == null ? null : _entryId(credited),
  );
  _noteArrival(fixture, invoice, buyer, supplier.id);
  return LinkedDeliveryState.delivered;
}

/// Notes for what the supplier is told that [invoice] is in the inbox of [buyer], by its link with [supplierId].
void _noteArrival(DemoFixture fixture, Invoice invoice, String buyer, String supplierId) {
  final links = demoPartyLinks(fixture, fixture.stores.at(DemoSpaceKey.home).buying.suppliers);
  final link = links.supplierLinkWith(buyer, supplierId, invoice.workspaceId);
  if (link == null) return;
  demoSupplierToldBook(fixture).arrived(_entryId(invoice.id), (
    seller: invoice.workspaceId,
    buyer: buyer,
    invoiceId: invoice.id,
    linkId: link,
  ));
}

/// The visitor's rights over what linked businesses sent to [id].
Future<DemoInboxGates> demoInboxGates(DemoFixture fixture, String id) async => (
  sees: await demoHoldsRight(fixture, id, 'viewFinances'),
  records: await demoHoldsRight(fixture, id, 'managePurchases'),
  purchasesOn: demoRecordsPurchases(fixture, id),
);

/// The entry of the invoice [invoiceId] in the buyer's inbox.
String _entryId(String invoiceId) => 'demo-linked-$invoiceId';

/// [invoice] as the inbox of its buyer holds it: the seller's lines, totals and account, under the buyer's own [supplier].
LinkedInvoiceEntry _entryOf(
  DemoFixture fixture,
  Invoice invoice,
  Supplier supplier,
  FakeEInvoiceInboxRepository inbox,
) {
  final seller = demoBusiness(fixture, invoice.workspaceId);
  final credited = invoice.creditOfInvoiceId;
  final corrects = credited == null
      ? null
      : fixture
            .space(DemoSpaceKey.of(invoice.workspaceId))
            .money
            .invoices
            .where((i) => i.id == credited)
            .firstOrNull;
  final rates = invoice.vatTotals;
  final gross = (rates.isEmpty ? invoice.totalCents : rates.fold(0, (sum, t) => sum + t.grossCents)).abs();
  final net = (rates.isEmpty ? invoice.totalCents : rates.fold(0, (sum, t) => sum + t.netCents)).abs();
  final stated = _plain(invoice.sellerParty?.vatId ?? '');
  final recorded = _plain(supplier.taxIdentifier);
  final buyer = invoice.buyerParty;
  final lines = _linesOf(invoice);
  final accounts = demoPayToOf(invoice, seller.paymentInstructions);
  InboxDocument document([SameNumberAs? as]) => InboxDocument(
    id: _entryId(invoice.id),
    number: invoice.number,
    issueDate: isoDay(invoice.issuedAt),
    currency: invoice.currency,
    supplierName: invoice.workspaceName,
    supplierId: supplier.id,
    supplierNumber: supplier.number,
    grossCents: gross,
    netCents: net,
    taxCents: gross - net,
    dueDate: switch (invoice.dueOn) {
      final due? => isoDay(due),
      null => null,
    },
    status: InboxStatus.received,
    documentType: credited == null ? '380' : '381',
    isDelivered: true,
    isFile: false,
    origins: const {InboxOrigin.linked},
    sameNumberAs: as,
    checkReasons: [
      if (inbox.documents.any((d) => d.supplierId == supplier.id && _plain(d.number) == _plain(invoice.number)))
        InboxCheck.sameNumber,
      if (stated.isNotEmpty && recorded.isNotEmpty && stated != recorded) InboxCheck.taxNumber,
    ],
  );
  LinkedInvoiceEntry entry(InboxDocument document) => LinkedInvoiceEntry(
    document: document,
    lines: lines,
    supplierName: supplier.name,
    orderReference: switch (buyer?.orderReference ?? '') {
      '' => buyer?.reference ?? '',
      final order => order,
    },
    creditedNumber: corrects?.number ?? '',
    accounts: accounts,
  );
  final alone = document();
  final as = inbox.sameNumberAs(alone, entry: entry(alone));
  return entry(as == null ? alone : document(as));
}

/// The one of [orders] to [supplierId] whose number stands in what its invoice says of an order; null for none or several.
LinkedRecord? demoOrderNamed(List<PurchaseOrder> orders, String supplierId, String said) {
  final text = said.toUpperCase();
  bool names(String number) =>
      RegExp('(^|[^A-Z0-9])${RegExp.escape(number.toUpperCase())}(\$|[^A-Z0-9])').hasMatch(text);
  final named = [
    for (final o in orders)
      if (o.supplierId == supplierId && o.state != PurchaseOrderState.draft && o.state != PurchaseOrderState.cancelled)
        if (o.documentNumber ?? o.reference case final number when names(number))
          (id: o.id, number: number, state: o.state.name),
  ];
  return named.length == 1 ? named.single : null;
}

/// A number without its spaces, marks and case, to be compared.
String _plain(String number) => number.replaceAll(RegExp('[^A-Za-z0-9]'), '').toUpperCase();

/// What [invoice] charged line by line, not what was paid on it; a credit note's amounts are positive.
List<LinkedInvoiceLine> _linesOf(Invoice invoice) => [
  for (final line in invoice.lines)
    if (invoice.creditOfInvoiceId != null || line.amountCents > 0 || line.vatPercent > 0)
      () {
        final sold = line.commercial;
        final net = line.netCents ?? (line.amountCents * 100 / (100 + line.vatPercent)).round();
        return LinkedInvoiceLine(
          text: line.label,
          netCents: net.abs(),
          taxCents: line.amountCents.abs() - net.abs(),
          vatPercent: line.vatPercent,
          quantity: sold is CommercialLineV1 ? double.parse(sold.quantity.text) : line.quantity.toDouble(),
          unit: sold is CommercialLineV1 ? sold.unit.label : '',
          isService: sold is! CommercialLineV1 || sold.supply != CommercialSupply.goods,
        );
      }(),
];
