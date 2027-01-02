// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- Kessler Conseil: the Demo's freelancer. A one-person consultancy in
// Pézenas (France, euros), owned by Bruno, of the kind `freelancer` and with no
// places: the features of a new space with the kind's reviewed profile applied
// on top, as the kind sheet applies it. It sells to four customers who need no
// account (a business with no VAT number, a person, a business that is also a
// practice of the Demo, and the Demo's reference business), keeps one quote the customer accepted and one for the
// reference business that waits for an answer (3,500.00 net, then 3,114.00), two invoices
// beside the one the journey issues from that quote, and owes a printer. Its project, a website, was ordered at a fixed
// price that is invoiced and paid (A4, EUR 1,800.00), and the printer's bill follows a purchase order of that project.
//
// The figures are fixed so the journey can reconcile them. The quote (revision
// 2): 1.5 h of consulting at EUR 90.00 net and a EUR 400.00 training = EUR 535.00
// net + 20 % VAT = EUR 642.00. A2 is EUR 60.00 and nothing is paid; A3 is
// EUR 108.00 and paid; the printer's bill is EUR 120.00 and unpaid. They are
// arithmetic fixtures, not a tax treatment of any jurisdiction.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show yearMonth;
import 'package:meta/meta.dart';

import '../../../features/money/domain/service_fulfilment.dart';
import '../../../features/workspace/domain/business_kind_proposal.dart';
import '../../../features/workspace/domain/member.dart';
import '../../../features/workspace/domain/workspace.dart';
import '../../../features/workspace/domain/workspace_feature.dart';
import '../../../features/workspace/domain/workspace_permission.dart';
import '../../time/calendar_days.dart';
import '../data/business_kind_repository.dart';
import '../data/demo_customers_domain.dart';
import '../data/demo_money.dart';
import '../data/demo_orders_domain.dart' show OrderType;
import '../data/fake_billing_customers.dart';
import '../data/fake_billing_party_links.dart';
import '../data/fake_customer_orders.dart';
import '../data/fake_customer_quotes.dart';
import '../data/fake_service_fulfilments.dart';
import '../data/purchase_order_repository.dart';
import '../data/purchase_repository.dart';
import '../data/quotes/demo_quotes_domain.dart';
import '../data/supplier_repository.dart';
import '../data/workspace_repository.dart';
import '../demo_fixture.dart';
import '../demo_persona.dart';
import '../demo_space_ids.dart';
import '../demo_spaces.dart';
import 'demo_billing_customer_seed.dart' show demoKesslerCustomerId;
import 'demo_freelancer_notices.dart';
import 'demo_practice_seed.dart' show demoPracticeSpace;
import 'demo_shared_order_seed.dart';
import 'demo_shop_seed.dart' show demoMarketAtelierId, demoShopSpace;
import 'purchasing/demo_purchasing_domain.dart'; // #4404 the purchases through the Demo's door

const _name = 'Kessler Conseil';

/// The customer who is a person in her own name, and the one that is a
/// business run by the practice's owner: each reads its own invoices through
/// a grant the business issued (demo_billing_access_seed.dart).
const demoKesslerChiaraId = 'kessler-customer-chiara';
const demoKesslerLindnerId = 'kessler-customer-lindner';

/// The country of the business and of the customers near it.
const _country = 'FR';

/// The project of the business: the website of the Domaine des Aires.
const demoKesslerProjectId = 'kessler-project-website';

/// The customer the project is for.
const _airesId = 'kessler-customer-aires';

/// The number of the invoice of the project's order, and how many days ago it was issued.
const _websiteInvoice = 'KC-2026-0004', _websiteInvoiceDaysAgo = 5;

/// The supplier's bill, the purchase order it follows, and what was ordered.
const _printerBillId = 'kessler-bill-printer', _printerOrderId = 'kessler-order-printer';
const _printed = 'Printing, workshop handouts';

/// The customer that is the Demo's reference business, linked to it.
const _atelierCustomerId = 'kessler-customer-atelier';

/// The customers, none of them with an account here.
const _customers = <BillingParty>[
  BillingParty(
    subjectId: _airesId,
    revision: 1,
    capacity: 'business',
    draft: BillingPartyDraft(
      company: 'Domaine des Aires',
      street: '2 chemin des Vignes',
      postalCode: '34120',
      city: 'Pézenas',
      countryCode: _country,
    ),
  ),
  BillingParty(
    subjectId: demoKesslerChiaraId,
    revision: 1,
    capacity: 'consumer',
    draft: BillingPartyDraft(
      firstName: 'Chiara',
      lastName: 'Bernard',
      street: '14 rue du Four',
      postalCode: '34500',
      city: 'Béziers',
      countryCode: _country,
    ),
  ),
  BillingParty(
    subjectId: demoKesslerLindnerId,
    revision: 1,
    capacity: 'business',
    draft: BillingPartyDraft(
      company: 'Lindner Beratung',
      street: 'Kastanienallee 12',
      postalCode: '10435',
      city: 'Berlin',
      countryCode: 'DE',
      vatId: 'DE811234567',
    ),
  ),
  // the street is the one the business had before it moved: its own details differ
  BillingParty(
    subjectId: _atelierCustomerId,
    revision: 1,
    capacity: 'business',
    draft: BillingPartyDraft(
      company: 'Atelier du Marché',
      street: '11 rue de la Foire',
      postalCode: '34120',
      city: 'Pézenas',
      countryCode: _country,
      legalId: '81234567800017',
    ),
  ),
];

String _customerName(String subjectId) => _customers
    .where((c) => c.subjectId == subjectId)
    .map((c) => c.displayName)
    .firstOrNull ?? subjectId;

/// The postal block of a customer, as the invoice prints it.
String _customerAddress(String subjectId) {
  final d = _customers
      .where((c) => c.subjectId == subjectId)
      .map((c) => c.draft)
      .firstOrNull;
  return d == null ? '' : '${d.street}, ${d.postalCode} ${d.city}';
}

Map<String, bool> _flags() {
  final fresh = defaultFeatureFlagsForNewWorkspace();
  return {
    ...fresh,
    ...proposalFor(
      profile: demoKindProfile('freelancer'),
      raw: resolveEnabledFeatures(fresh),
      country: _country,
    ).flags,
    WorkspaceFeature.workspaceOverview.dbKey: true,
    WorkspaceFeature.projectSchedule.dbKey: true,
    // its project is sold and supplied by orders
    WorkspaceFeature.salesOrders.dbKey: true,
    WorkspaceFeature.purchaseOrders.dbKey: true,
    // what it sells to a linked business goes straight there
    WorkspaceFeature.interWorkspaceOrders.dbKey: true,
  };
}

/// The business as its owner set it up: French, in euros, registered for VAT.
Workspace demoFreelancerSpace() => Workspace(
  id: demoFreelancerSpaceId,
  rolePermissions: everydayMatrix(),
  name: _name,
  countryCode: _country,
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'KESSLER2026',
  featureFlags: _flags(),
  environment: 'prod',
  address: '8 rue des Remparts, 34120 Pézenas',
  street: '8 rue des Remparts',
  postalCode: '34120',
  city: 'Pézenas',
  vatRegime: 'vat_registered',
  legalId: '81234567800019',
  // an invented account: its check digits are right, its bank code is nobody's
  paymentInstructions: const {'iban': 'FR76 9993 4000 4200 0123 4567 838'},
  branding: const {
    'seed_color': '#7C3AED',
    'pattern': 'dots',
    'symbol_text': 'KC',
    'symbol_color': '#7C3AED',
  },
);

/// Bruno owns the business, and nobody else is in it: ownership is the
/// membership of THIS business, never a global persona.
void seedFreelancerPeople(FakeWorkspaceRepository space) {
  final owner = DemoPersona.member.person;
  space
    ..myMember = Member(
      id: owner.memberId,
      workspaceId: demoFreelancerSpaceId,
      userId: owner.userId,
      isAdmin: true,
      isOwner: true,
      status: MemberStatus.active,
      // nobody chose a plan here, and the business sells no places
      subscriptionPct: 0,
    )
    ..memberNames[owner.memberId] = owner.name
    ..memberEmails[owner.memberId] = owner.email;
  // A customer with no account is a member row of the business with no user:
  // the financial subject its invoices and quotes name (#4164).
  for (final customer in _customers) {
    space
      ..otherMembers.add(
        Member(
          id: customer.subjectId,
          workspaceId: demoFreelancerSpaceId,
          userId: '',
          isAdmin: false,
          isOwner: false,
          status: MemberStatus.active,
          subscriptionPct: 0,
        ),
      )
      ..memberNames[customer.subjectId] = customer.displayName;
  }
}

const _lesson = StandaloneLine(
  description: 'Consulting',
  quantity: '1.5',
  unitCode: 'hour',
  unitLabel: 'h',
  unEceCode: 'HUR',
  unitPrice: '90',
);

/// The mats Kessler Conseil offers the Atelier, at [price] each: the same line in both revisions of the quote.
StandaloneLine _mats(String price) => StandaloneLine(
  lineId: 'kessler-line-mats',
  description: 'Yoga mat',
  quantity: '100',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: price,
);
const _straps = StandaloneLine(
  lineId: 'kessler-line-straps',
  description: 'Carrying strap',
  quantity: '48',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '5.50',
);
const _training = StandaloneLine(
  description: 'Training day',
  quantity: '1',
  unitCode: 'unit',
  unitLabel: 'day',
  unEceCode: 'DAY',
  unitPrice: '400',
);

FakeBillingCustomerRepository seedFreelancerBillingCustomers() {
  final repo = FakeBillingCustomerRepository();
  for (final customer in _customers) {
    repo.seed(demoFreelancerSpaceId, customer);
  }
  return repo;
}

/// The customers' quote: revision 1 was the consulting alone, revision 2 added
/// the training and is the one the customer accepted. Converting it issues the
/// real invoice through [invoicing], into the business's own money.
FakeCustomerQuoteRepository seedFreelancerQuotes(
  DateTime today,
  StandaloneInvoiceCommands invoicing, {
  String Function(String journal)? drawNumber, // #4996 the space's quotation series
}) {
  final issued = addCalendarDays(today, -12);
  return FakeCustomerQuoteRepository(clock: () => today, drawNumber: drawNumber)
    ..invoicing = invoicing
    ..seedSent(
      demoFreelancerSpaceId,
      subjectId: _airesId,
      lines: const [_lesson],
      extras: (notes: '', amendments: const [[_lesson, _training]]),
      issuedOn: issued,
      validUntil: addCalendarDays(today, 18),
    )
    ..seedAccepted(
      demoFreelancerSpaceId,
      0,
      decidedOn: addCalendarDays(today, -4),
    )
    // the mats for the Atelier, sent a second time with fewer euros and the straps
    ..seedSent(
      demoFreelancerSpaceId,
      subjectId: _atelierCustomerId,
      lines: [_mats('35')],
      extras: (notes: '', amendments: [[_mats('28.50'), _straps]]),
      issuedOn: addCalendarDays(today, -3),
      validUntil: addCalendarDays(today, 27),
    );
}

/// Takes the order of the project's website into [orders], at a fixed price: confirmed on the day the project began, and
/// invoiced by the invoice [seedFreelancerInvoices] issues; and the two orders it shares with the Atelier.
void seedFreelancerOrder(FakeCustomerOrderRepository orders, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  orders
    ..seedConfirmed(
      demoFreelancerSpaceId,
      subjectId: _airesId,
      lines: const [
        StandaloneLine(
          description: 'Website, fixed price',
          quantity: '1',
          unitCode: 'unit',
          unitLabel: 'unit',
          unEceCode: 'C62',
          unitPrice: '1500',
        ),
      ],
      orderedOn: addCalendarDays(today, -14),
      kind: const DemoOrderKind(type: OrderType.project, projectId: demoKesslerProjectId),
    )
    ..seedInvoicedLast(demoFreelancerSpaceId, _websiteInvoice, paidMinor: 180000);
  seedDemoSharedSalesOrders(orders, now, atelier: _atelierCustomerId);
}

/// Files the purchase order the printer's bill follows into [orders]: a hundred handouts for the project, all delivered.
void seedFreelancerPurchaseOrder(FakePurchaseOrderRepository orders, DateTime now) {
  final sent = addCalendarDays(now, -8);
  orders.orders.add(
    PurchaseOrder(
      id: _printerOrderId,
      reference: '${sent.year}-0001',
      supplierId: demoKesslerPrinter.id,
      supplierName: demoKesslerPrinter.name,
      state: PurchaseOrderState.received,
      currency: orders.currency,
      revision: 1,
      createdAt: sent,
      sentAt: sent,
      sentVia: 'print',
      projectId: demoKesslerProjectId,
      lines: [
        PurchaseOrderLine(
          lineNo: 1,
          description: _printed,
          quantity: 100,
          unit: 'piece',
          unitPriceCents: 100,
          vatRatePercent: 20,
          receivedQuantity: orderQuantityOf(100),
        ),
      ],
    ),
  );
  orders.billOrders[_printerBillId] = _printerOrderId;
}

/// The invoices the business already issued, each a single net line at 20 %: A2 (EUR 60.00, nothing paid), A3
/// (EUR 108.00) and A4 (EUR 1,800.00), the one of the project's order; both are paid in full. A5 (EUR 15.00) was refused by
/// its customer and is not paid.
void seedFreelancerInvoices(DemoMoney money, DateTime today) {
  // the business's one rate: what its invoices and the quote's conversion read
  money.vatRates = const [VatRate(id: 'kessler-vat-20', label: 'Standard', percent: 20, isDefault: true)];
  money.invoiceQueries.buyers.of = (id) =>
      (name: _customerName(id), address: _customerAddress(id));
  void issue(
    String id,
    String number,
    String subject,
    String what,
    int net, {
    required int daysAgo,
    bool paid = false,
    int? dueIn,
  }) {
    final issued = today.subtract(Duration(days: daysAgo));
    final gross = net + net ~/ 5;
    money.invoices.add(
      Invoice(
        id: id,
        workspaceId: demoFreelancerSpaceId,
        memberId: subject,
        number: number,
        issuedAt: issued,
        dueOn: dueIn == null ? null : addCalendarDays(issued, dueIn),
        title: what,
        lines: [
          InvoiceLine(
            label: what,
            amountCents: gross,
            vatPercent: 20,
            netCents: net,
            taxCents: gross - net,
          ),
        ],
        totalCents: gross,
        vatTotals: [
          InvoiceVatTotal(percent: 20, category: 'S', grossCents: gross, netCents: net, vatCents: gross - net),
        ],
        currency: 'EUR',
        memberName: _customerName(subject),
        memberAddress: _customerAddress(subject),
        workspaceName: _name,
        workspaceAddress: '8 rue des Remparts, 34120 Pézenas',
        issuerName: DemoPersona.member.person.name,
        signature: 'f' * 64,
        keepsOriginal: true,
      ),
    );
    if (!paid) return;
    final paymentId = 'ledger-$id';
    final period = yearMonth(issued.year, issued.month);
    money.ledger.add(
      LedgerEntry(
        id: paymentId,
        memberId: subject,
        kind: LedgerKind.credit,
        category: LedgerCategory.payment,
        amountCents: gross,
        description: 'Bank transfer',
        period: period,
        createdAt: issued,
        occurredOn: issued,
      ),
    );
    money.usePayment(paymentId, gross);
    money.invoiceMatchesStore[id] = InvoiceMatch(
      invoiceId: id,
      paidCents: gross,
      resolution: 'exact',
      paymentLedgerId: paymentId,
      matchedAt: issued,
      byName: _name,
    );
  }

  issue('kessler-a2', 'KC-2026-0002', demoKesslerChiaraId, 'Coaching session', 5000, daysAgo: 20);
  issue(
    demoLindnerInvoiceId,
    'KC-2026-0003',
    demoKesslerLindnerId,
    'Workshop preparation',
    9000,
    daysAgo: demoLindnerInvoiceDaysAgo,
    paid: true,
  );
  issue(
    'invoice-$_websiteInvoice',
    _websiteInvoice,
    _airesId,
    'Website, fixed price',
    150000,
    daysAgo: _websiteInvoiceDaysAgo,
    paid: true,
  );
  issue(
    demoLindnerRefusedInvoiceId,
    'KC-2026-0005',
    demoKesslerLindnerId,
    'Workshop handouts',
    1250,
    daysAgo: demoLindnerRefusedInvoiceDaysAgo,
    dueIn: _lindnerRefusedDueIn,
  );
  // Chiara declared her payment of the EUR 60.00 invoice; Bruno has not
  // confirmed it yet: a pending payment event of hers (what the invoicing home
  // counts "to confirm") and the claim on the invoice it names (0797), so it is
  // owed but no longer "to collect". Its id is a declaration's (the
  // `evt-payment-` the Demo's own declarations take), so Me reads it as the
  // event she may take back and drops the claim once Bruno decides it.
  const declaredId = 'evt-payment-kessler-a2';
  money.eventRepository?.events.add(
    demoDeclaredPayment(
      declaredId,
      demoKesslerChiaraId,
      addCalendarDays(today, -2),
      cents: 6000,
      invoice: (id: 'kessler-a2', number: money.invoices.firstWhere((i) => i.id == 'kessler-a2').number),
    ),
  );
  money.claims[declaredId] = ['kessler-a2'];
}

/// The printer the business buys from: of its unpaid bill, and of the proofs on its project.
const demoKesslerPrinter = Supplier(
  id: 'kessler-supplier-printer',
  number: '1',
  name: 'Imprimerie du Pays d’Oc',
  countryCode: _country,
);

/// Whom the business buys from and what it owes: the printer among its [suppliers], and its bill, EUR 120.00, unpaid.
void seedFreelancerPurchases(FakeSupplierRepository suppliers, FakePurchaseRepository purchases, DateTime today) {
  suppliers.suppliers.add(demoKesslerPrinter);
  final received = addCalendarDays(today, -6);
  purchases.addApprovedBill(
    PurchaseDetail(
      summary: PurchaseSummary(
        id: _printerBillId,
        kind: PurchaseKind.bill,
        state: PurchaseState.draft,
        category: 'Printing',
        reference: 'IMP-2026-118',
        currency: 'EUR',
        grossCents: 12000,
        receivedOn: received,
      ),
      revision: 1,
      lines: const [
        PurchaseLine(
          lineNo: 1,
          description: _printed,
          grossCents: 12000,
          netCents: 10000,
          taxCents: 2000,
          taxRatePercent: 20,
          recoverableTaxCents: 2000,
          recognitionKind: 'operating',
        ),
      ],
      sources: const [],
      supplierName: demoKesslerPrinter.name,
      dueOn: addCalendarDays(today, 24),
    ),
    demoKesslerPrinter.id,
  );
}

/// The engagement of the training Kessler Conseil was ordered: opened from the
/// accepted quote's training line, started and done before any invoice exists.
/// Its invoice and payments come later and are read beside it, never in it.
Future<void> seedFreelancerEngagement(
  FakeServiceFulfilmentRepository engagements,
  FakeCustomerQuoteRepository quotes,
) async {
  final quote = await quotes.quote(demoFreelancerSpaceId, quotes.seededId(demoFreelancerSpaceId, 0));
  final training = quote.revisions.last.lines.firstWhere((l) => l.description == _training.description);
  final opened = await engagements.openFromLine(
    demoFreelancerSpaceId,
    requestId: 'kessler-engagement-open',
    kind: CommercialSourceKind.quote,
    id: quote.id,
    lineId: training.lineId!,
  );
  var state = opened.fulfilment;
  for (final to in [FulfilmentState.started, FulfilmentState.done]) {
    state = await engagements.transition(
      demoFreelancerSpaceId,
      state.id,
      expectedRevision: state.revision,
      to: to,
      requestId: 'kessler-engagement-${to.wire}',
    );
  }
}

// ── #4168 the customer links ────────────────────────────────────────────────
// Kessler Conseil's customer Lindner Beratung is the Berlin practice (`ws-7`):
// Bruno asked with the practice's business id and Ada, its owner, confirmed.
// The link grants nothing: Ada reads Lindner Beratung's invoices through the
// billing-access grant she accepted, never through the link. The rights are the
// persona's own, as live mode reads them: asking needs `manageBillingCustomers`
// in the seller, answering an admin of the business asked. A new request tells
// the business asked once in its inbox, and its answer ends the notice.

/// The Demo's verified link: Lindner Beratung → the Berlin practice.
@visibleForTesting
const demoLindnerLinkId = 'demo-link-lindner';

/// The invoice Kessler Conseil delivered to Lindner Beratung on the day it was issued, since the link was confirmed.
const demoLindnerInvoiceId = 'kessler-a3';
const demoLindnerInvoiceDaysAgo = 9;

/// The invoice Lindner Beratung refused, how many days after it was issued it is due, and the days it was issued and refused.
const demoLindnerRefusedInvoiceId = 'kessler-a5';
const _lindnerRefusedDueIn = 14;
const demoLindnerRefusedInvoiceDaysAgo = 4, demoLindnerRefusedDaysAgo = 2;

/// Why it was refused, and the days to pay the practice asked for: the invoice came again with them.
const demoLindnerRefusedReason = 'We agreed on 30 days to pay. Please send it again with that date.';
const demoLindnerAgreedDueIn = 30;

/// How many days ago Bruno asked, and how many days Ada took to confirm.
const demoLindnerAskedDaysAgo = 20;
const demoLindnerAnsweredAfterDays = 1;

/// The two links of the Domaine des Aires, which runs the Épicerie du Marché and the Kontorhaus: an invoice made out to it
/// asks which of the two it goes to. The Kontorhaus does not hold Kessler Conseil as its supplier.
const _airesShopLinkId = 'demo-link-aires-shop', _airesHouseLinkId = 'demo-link-aires-house';

/// The links of the reference business and Kessler Conseil, which hold each other as customer.
const _atelierLinkId = 'demo-link-atelier', _kesslerLinkId = 'demo-link-kessler';

/// How many days before the Demo's day those two were linked in both directions, and how many days the answer took.
const demoPairAskedDaysAgo = 40, demoPairAnsweredAfterDays = 1;

/// The request that waits for Ada: the shop Épicerie du Marché holds the reference business as its customer.
const _marketLinkId = 'demo-link-marche';

/// How many days ago the shop asked.
const _marketAskedDaysAgo = 2;

/// The id of the notice of the link [linkId] in the inbox of the business asked.
String _noticeOf(String linkId) => 'demo-link-notice-$linkId';

/// Tells the reference business of the request that waits for it, once in a session.
void demoTellWaitingLink(DemoFixture fixture) {
  if (fixture.events.events.any((e) => e.id == _noticeOf(_marketLinkId))) return;
  demoTellLinkAsked(
    fixture,
    demoFirstSpaceId,
    _noticeOf(_marketLinkId),
    _marketLinkId,
    'billing_party_link_requested',
    at: fixture.seededAt.subtract(const Duration(days: _marketAskedDaysAgo)),
  );
}

/// The Demo session's links: between businesses, so one set for the fixture,
/// whichever space is open and whoever the persona is.
FakeBillingPartyLinkRepository demoBillingPartyLinks(DemoFixture fixture) =>
    _linkSessions[fixture] ??= _seedLinks(fixture);

final _linkSessions = Expando<FakeBillingPartyLinkRepository>('customer links');

/// The Demo's businesses by name, whichever persona reads: the asking business's name is what the business asked
/// reads, member there or not.
Map<String, String> demoBusinessNames(DemoFixture fixture) => {
  for (final w in fixture.workspaces.workspaces) w.id: w.name,
  for (final w in [demoFreelancerSpace(), demoPracticeSpace(), demoShopSpace()]) w.id: w.name,
};

/// The Demo business [id] as it is set up now, whether or not the visitor belongs to it.
Workspace demoBusiness(DemoFixture fixture, String id) => [
  ...fixture.workspaces.workspaces,
  demoFreelancerSpace(),
  demoPracticeSpace(),
  demoShopSpace(),
].firstWhere((w) => w.id == id);

/// Whether the Demo business [id] records purchases.
bool demoRecordsPurchases(DemoFixture fixture, String id) =>
    resolveEnabledFeatures(demoBusiness(fixture, id).featureFlags).contains(WorkspaceFeature.purchases);

Future<Member?> _mine(DemoFixture fixture, String workspaceId) async => (await fixture.workspaces.fetchMyMembers())
    .where((m) => m.workspaceId == workspaceId && m.status == MemberStatus.active)
    .firstOrNull;

/// The persona as an active member of [workspaceId]; null when they are none there.
Future<Member?> demoMemberOf(DemoFixture fixture, String workspaceId) => _mine(fixture, workspaceId);

/// Whether [memberId], whoever has the Demo open, is an active member of [workspaceId] who holds [right] there.
bool demoMemberHolds(DemoFixture fixture, String workspaceId, String memberId, WorkspacePermission right) {
  // the business's own people, also while the open person is none of them
  final own = fixture.listings.where((l) => l.id == workspaceId).firstOrNull;
  final member = own == null
      ? [
          fixture.workspaces.myMember,
          ...fixture.workspaces.otherMembers,
        ].where((m) => m.id == memberId).firstOrNull
      : own.memberOf(memberId);
  return member?.status == MemberStatus.active &&
      effectivePermissions(member, demoBusiness(fixture, workspaceId)).contains(right);
}

/// Whether the persona holds the right named [right] in [workspaceId] (#4690: shared by the businesses' links).
Future<bool> demoHoldsRight(DemoFixture fixture, String workspaceId, String right) async => effectivePermissions(
  await _mine(fixture, workspaceId),
  fixture.workspaces.workspaces.where((w) => w.id == workspaceId).firstOrNull,
).any((p) => p.name == right);

/// Whether the persona administers [workspaceId].
Future<bool> demoAdminOf(DemoFixture fixture, String workspaceId) async {
  final m = await _mine(fixture, workspaceId);
  return m != null && (m.isAdmin || m.isOwner);
}

FakeBillingPartyLinkRepository _seedLinks(DemoFixture fixture) {
  final repository = FakeBillingPartyLinkRepository(
    businesses: demoBusinessNames(fixture),
    clock: () => fixture.seededAt,
    mayManage: (workspaceId) => demoHoldsRight(fixture, workspaceId, WorkspacePermission.manageBillingCustomers.name),
    isAdminOf: (workspaceId) => demoAdminOf(fixture, workspaceId),
    onRequested: (target, linkId) =>
        demoTellLinkAsked(fixture, target, _noticeOf(linkId), linkId, 'billing_party_link_requested'),
    onEnded: (linkId, state) => demoEndLinkNotice(fixture, _noticeOf(linkId), state.name),
  );
  for (final key in DemoSpaceKey.values) {
    for (final p in fixture.stores.at(key).billingCustomers.of(key.id)) {
      repository.customerNames[p.subjectId] = p.displayName;
    }
  }
  final asked = fixture.seededAt.subtract(const Duration(days: demoLindnerAskedDaysAgo));
  for (final (id, customer, target) in const [
    (demoLindnerLinkId, demoKesslerLindnerId, demoPracticeSpaceId),
    (_airesShopLinkId, _airesId, demoShopSpaceId),
    (_airesHouseLinkId, _airesId, demoSecondSpaceId),
  ]) {
    repository.seedConfirmed(
      linkId: id,
      seller: demoFreelancerSpaceId,
      subjectId: customer,
      targetWorkspaceId: target,
      requestedAt: asked,
      decidedAt: asked.add(const Duration(days: demoLindnerAnsweredAfterDays)),
    );
  }
  final paired = fixture.seededAt.subtract(const Duration(days: demoPairAskedDaysAgo));
  for (final (id, seller, customer, target) in const [
    (_atelierLinkId, demoFreelancerSpaceId, _atelierCustomerId, demoFirstSpaceId),
    (_kesslerLinkId, demoFirstSpaceId, demoKesslerCustomerId, demoFreelancerSpaceId),
  ]) {
    repository.seedConfirmed(
      linkId: id,
      seller: seller,
      subjectId: customer,
      targetWorkspaceId: target,
      requestedAt: paired,
      decidedAt: paired.add(const Duration(days: demoPairAnsweredAfterDays)),
    );
  }
  repository.seedRequested(
    linkId: _marketLinkId,
    seller: demoShopSpaceId,
    subjectId: demoMarketAtelierId,
    targetWorkspaceId: demoFirstSpaceId,
    requestedAt: fixture.seededAt.subtract(const Duration(days: _marketAskedDaysAgo)),
  );
  return repository;
}
