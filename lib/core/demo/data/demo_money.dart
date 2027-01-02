// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/money/domain/billing_rules.dart' show BillingRules, BillingRunOverview;
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/einvoice_gateway.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/fee_band.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/package.dart';
import 'package:deskilo/features/money/domain/payment_intent.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo/features/money/domain/payment_provider.dart';
import 'package:deskilo/features/money/domain/price_negotiation.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/domain/subscription_levels.dart';
import 'package:deskilo/features/money/domain/usage_record.dart';
import 'package:deskilo/features/money/domain/vat_period_lock.dart';
import 'package:deskilo/features/money/domain/workspace_status.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';

import '../../failure/saved_as_seen.dart' show ChangeNotes;
import '../../time/calendar_days.dart';
import '../demo_names.dart';
import '../demo_space_ids.dart';
import '../seed/demo_studio_activities.dart' show demoStudioYogaCategory, demoStudioYogaCategoryId;
import '../seed/demo_studio_course.dart' show demoStudioCoursePriceMinor, demoStudioCourseServiceId;
import 'demo_answered_requests.dart';
import 'demo_bank_domain.dart' show BankEntryToPost;
import 'demo_feature_gate.dart';
import 'event_repository.dart';
import 'fixture_clock.dart';
import 'lease_commitment_repository.dart';
import 'money/demo_accounting_source_queries.dart';
import 'money/demo_billing_rules_repository.dart';
import 'money/demo_commercial_terms_repository.dart';
import 'money/demo_consumed_goods.dart';
import 'money/demo_document_numbering.dart';
import 'money/demo_dunning_repository.dart';
import 'money/demo_einvoice_transmissions.dart';
import 'money/demo_expense_repository.dart';
import 'money/demo_invoice_commands.dart';
import 'money/demo_invoice_queries.dart';
import 'money/demo_member_account_commands.dart';
import 'money/demo_member_account_queries.dart';
import 'money/demo_money_seeds.dart';
import 'money/demo_payment_gateway_repository.dart';
import 'money/demo_payment_reports.dart';
import 'money/demo_report_template_repository.dart';
import 'money/demo_standalone_invoice_commands.dart';
import 'money/demo_tax_reporting_repository.dart';
import 'money/demo_use_catalogue.dart';
import 'money/standalone/demo_deposit_rate_pairs.dart' show DemoFormerPercent;
import 'till/demo_till_figures.dart';

// #4569 -- the port adapters a test narrows to serve one port its own way.
export 'money/demo_accounting_source_queries.dart';
export 'money/demo_billing_rules_repository.dart';
export 'money/demo_commercial_terms_repository.dart';
export 'money/demo_document_numbering.dart';
export 'money/demo_dunning_repository.dart';
export 'money/demo_einvoice_transmissions.dart';
export 'money/demo_expense_repository.dart';
export 'money/demo_invoice_action_commands.dart';
export 'money/demo_invoice_commands.dart';
export 'money/demo_invoice_queries.dart';
export 'money/demo_member_account_commands.dart';
export 'money/demo_member_account_queries.dart';
export 'money/demo_payment_gateway_repository.dart';
export 'money/demo_report_template_repository.dart';
export 'money/demo_standalone_invoice_commands.dart';
export 'money/demo_tax_reporting_repository.dart';

/// #3631 -- the reference business's class: Yoga, a class for twelve in the studio, added with the last money steps.
const demoStudioClassId = 'demo-service-yoga';

const demoStudioClass = ServiceItem(
    id: demoStudioClassId, workspaceId: 'ws-1', name: 'Yoga', priceCents: 1800, active: true, durationMinutes: 60,
    session: ServiceSessionFacts(
        offeredAs: ServiceOffer.klass, usualCapacity: 12, roomKind: 'Studio', delivery: ServiceDelivery.onSite));

/// The other classes the reference business offers, at what a place in them costs.
const demoStudioClasses = [
  ServiceItem(
      id: 'demo-service-yoga-flow', workspaceId: 'ws-1', name: 'Yoga flow', priceCents: 1800, active: true,
      durationMinutes: 60,
      session: ServiceSessionFacts(
          offeredAs: ServiceOffer.klass, usualCapacity: 12, roomKind: 'Studio', delivery: ServiceDelivery.onSite)),
  ServiceItem(
      id: 'demo-service-pilates', workspaceId: 'ws-1', name: 'Pilates', priceCents: 2200, active: true,
      durationMinutes: 60,
      session: ServiceSessionFacts(
          offeredAs: ServiceOffer.klass, usualCapacity: 6, delivery: ServiceDelivery.onSite)),
  ServiceItem(
      id: 'demo-service-barre', workspaceId: 'ws-1', name: 'Barre', priceCents: 2000, active: true,
      durationMinutes: 60,
      session: ServiceSessionFacts(
          offeredAs: ServiceOffer.klass, usualCapacity: 8, roomKind: 'Studio', delivery: ServiceDelivery.onSite)),
  ServiceItem(
      id: 'demo-service-stretching', workspaceId: 'ws-1', name: 'Stretching', priceCents: 1500, active: true,
      durationMinutes: 60,
      session: ServiceSessionFacts(
          offeredAs: ServiceOffer.klass, usualCapacity: 8, roomKind: 'Studio', delivery: ServiceDelivery.onSite)),
];

/// #3637 -- the reference business's appointment: a massage of an hour in a cabin, a quarter of an hour
/// kept after it to tidy up, offered every half hour, a quarter of its price asked as a deposit.
const demoStudioMassageId = 'demo-service-massage';
const demoStudioMassage = ServiceItem(
    id: demoStudioMassageId, workspaceId: 'ws-1', name: 'Massage', priceCents: 6000, active: true, durationMinutes: 60,
    session: ServiceSessionFacts(offeredAs: ServiceOffer.appointment, usualCapacity: 1, roomKind: 'Cabine',
        delivery: ServiceDelivery.onSite,
        appointment: AppointmentTimes(bufferAfter: 15, step: 30, depositPercent: 25)));

/// #3631 -- Studio Brighton's two classes, in pence: Yoga Flow for twelve, Pilates Mat for eight, in a studio room.
const demoStudioYogaFlowId = 'demo-studio-yoga-flow';
const demoStudioPilatesMatId = 'demo-studio-pilates-mat';
const demoBrightonClasses = [
  // joined on request, at the price of a workshop
  ServiceItem(
    id: 'demo-service-advanced-inversions',
    workspaceId: demoStudioSpaceId,
    name: 'Advanced inversions',
    priceCents: 2500,
    active: true,
    category: demoStudioYogaCategory,
    categoryId: demoStudioYogaCategoryId,
    durationMinutes: 60,
    session: ServiceSessionFacts(
      offeredAs: ServiceOffer.klass,
      usualCapacity: 6,
      roomKind: 'Studio',
      delivery: ServiceDelivery.onSite,
    ),
  ),
  ServiceItem(
    id: demoStudioYogaFlowId,
    workspaceId: demoStudioSpaceId,
    name: 'Yoga Flow',
    priceCents: 1200,
    active: true,
    category: demoStudioYogaCategory,
    categoryId: demoStudioYogaCategoryId,
    durationMinutes: 60,
    session: ServiceSessionFacts(
      offeredAs: ServiceOffer.klass,
      usualCapacity: 12,
      roomKind: 'Studio',
      delivery: ServiceDelivery.onSite,
    ),
  ),
  ServiceItem(
    id: demoStudioPilatesMatId,
    workspaceId: demoStudioSpaceId,
    name: 'Pilates Mat',
    priceCents: 1400,
    active: true,
    category: demoStudioYogaCategory,
    categoryId: demoStudioYogaCategoryId,
    durationMinutes: 45,
    session: ServiceSessionFacts(
      offeredAs: ServiceOffer.klass,
      usualCapacity: 8,
      roomKind: 'Studio',
      delivery: ServiceDelivery.onSite,
    ),
  ),
];

/// The service of the studio's catalogue a hired room is invoiced as.
const demoBrightonRoomHire = ServiceItem(
  id: 'demo-studio-room-hire',
  workspaceId: demoStudioSpaceId,
  name: 'Room hire',
  priceCents: 0,
  active: true,
);

/// The service of the studio's catalogue that is given as a course, its price that of the whole course.
const demoBrightonCourse = ServiceItem(
  id: demoStudioCourseServiceId,
  workspaceId: demoStudioSpaceId,
  name: 'Breathwork course',
  priceCents: demoStudioCoursePriceMinor,
  active: true,
  durationMinutes: 60,
  session: ServiceSessionFacts(
    offeredAs: ServiceOffer.course,
    usualCapacity: 8,
    roomKind: 'Studio',
    delivery: ServiceDelivery.onSite,
  ),
);

/// Studio Brighton's two appointments, in pence, each an hour on the hour: a deep-tissue massage in the treatment room,
/// which Emil gives, and a private lesson in a studio room, which Dalia and Emil give. The desk hands one from Emil to
/// Dalia: the lesson she gives, never the massage she does not.
const demoBrightonDeepTissueId = 'demo-studio-deep-tissue';
const demoBrightonPrivateLessonId = 'demo-studio-private-lesson';
const demoBrightonAppointments = [
  ServiceItem(
    id: demoBrightonDeepTissueId,
    workspaceId: demoStudioSpaceId,
    name: 'Deep-tissue massage',
    priceCents: 5500,
    active: true,
    durationMinutes: 60,
    session: ServiceSessionFacts(
      offeredAs: ServiceOffer.appointment,
      usualCapacity: 1,
      roomKind: 'Treatment',
      delivery: ServiceDelivery.onSite,
      appointment: AppointmentTimes(step: 60),
    ),
  ),
  ServiceItem(
    id: demoBrightonPrivateLessonId,
    workspaceId: demoStudioSpaceId,
    name: 'Private lesson',
    priceCents: 4000,
    active: true,
    durationMinutes: 60,
    session: ServiceSessionFacts(
      offeredAs: ServiceOffer.appointment,
      usualCapacity: 1,
      roomKind: 'Studio',
      delivery: ServiceDelivery.onSite,
      appointment: AppointmentTimes(step: 60),
    ),
  ),
];

/// #4578 -- the studio's passes as the till sells them: a catalogue item each, priced as the pass (demo_session_seed.dart
/// names them as the products' till items), added with the class.
const demoStudioPassTenId = 'demo-service-pass-ten';
const demoStudioPassTrialId = 'demo-service-pass-trial';
/// #4819 -- named in the language the Demo was entered in.
List<ServiceItem> get demoStudioPasses => [
  ServiceItem(id: demoStudioPassTenId, workspaceId: 'ws-1', name: DemoNames.of(DemoName.tenClassCard),
      priceCents: 12000, active: true),
  ServiceItem(id: demoStudioPassTrialId, workspaceId: 'ws-1', name: DemoNames.of(DemoName.trialClass),
      priceCents: 1500, active: true),
];

/// The reference space's one package, as /billing lists it: #4860 what Farid
/// Haddad bought and released is this package, at its price.
const demoDayPack = Package(id: 'package-5', workspaceId: 'ws-1', name: '5-day pack', days: 5, priceCents: 4000);

/// #4718 P4 -- the space's carnet of 10 half-days and its 5-day pack as the till sells them: a catalogue item each, priced
/// as the pass (DemoUseCatalogue names them as the passes' till items).
const demoCarnetTenItem = 'demo-service-carnet-ten';
const demoDayPackItem = 'demo-service-day-pack';
const demoCoworkingPasses = [
  ServiceItem(id: demoCarnetTenItem, workspaceId: 'ws-1', name: '10 half-days', priceCents: 15000, active: true),
  ServiceItem(id: demoDayPackItem, workspaceId: 'ws-1', name: '5-day pack', priceCents: 4000, active: true),
];

/// #4051 -- the days the Demo business gives its customers to pay: its default payment-term profile, Net 10. An issued
/// invoice falls due this many days after its issue day, as the server's maturity freeze sets it.
const demoDueDays = 10;

/// The day an invoice issued at [issuedAt] falls due: [demoDueDays] calendar days after its issue day.
DateTime demoDueOn(DateTime issuedAt) =>
    addCalendarDays(DateTime(issuedAt.year, issuedAt.month, issuedAt.day), demoDueDays);

/// #4569 -- the Demo's in-memory money: the store every money port adapter reads and writes, and the adapters
/// themselves; recorded payments are captured for assertions (they only become ledger credits after confirmation).
class DemoMoney with DemoClaimsStore, DemoConsumedGoodsStore {
  /// VAT declarations (0107), newest period first on read.
  final List<VatDeclaration> vatDeclarations = [];

  /// #2357 — the basis the fake prepares on (the server reads the space's).
  VatTaxPointBasis vatReturnBasis = VatTaxPointBasis.invoiceDate;
  /// The periods whose return is filed.
  List<VatPeriodLock> get filedPeriods => vatPeriodLocksOf(vatDeclarations);

  /// The input VAT of the space's expenses and bills, for the return; none until its purchases are joined.
  Iterable<VatInputAmount> Function() inputVat = () => const [];

  /// The figures of the space's till; null while none is joined.
  DemoTillFigures? Function() till = () => null;

  /// #2357 (0406) — what each filed return declared (`vat_return_entries`).
  final List<VatDeclaredAmount> vatDeclared = [];

  /// #488 — the in-memory report-image library.
  final Map<String, List<int>> reportImages = {};

  /// The immutable archive (0060); numbered by its series alone (demoDrawNumber, #4880).
  final invoices = <Invoice>[];
  int nextInvoiceId = 1; // the id of the next document, never its number

  /// #454 — per-workspace invoice-PDF template.
  InvoicePdfTemplate pdfTemplate = InvoicePdfTemplate.empty;

  /// Who changed which part of [pdfTemplate] and when, by the id of the part, as far as it is known.
  final ChangeNotes designNotes = {};

  /// #472 — per-workspace dunning policy.
  DunningRules dunningRules = DunningRules.defaults;

  /// #739 — per member: the deal the fake serves; proposals recorded.
  final negotiations = <String, PriceNegotiation>{};
  /// Per member: the confirmed deals in the order they were decided, once one was confirmed in this Demo. A deal that a
  /// later one follows stays here, for the months before the later one begins.
  final decidedDeals = <String, List<NegotiationDeal>>{};
  final proposedNegotiations = <({String memberId, int? feeCents, int? overageFeeCents, double? discountPercent, String note, int? subscriptionPct, Map<String, Map<String, int>> items})>[];
  int negotiationReads = 0;
  int sweeps = 0;

  /// #925 — the series as the fake holds them.
  final numberSequences = <String, NumberSequence>{
    'invoice': const NumberSequence(journal: 'invoice', prefix: 'INV-'),
  };
  NumberSequence? lastNumberSequence;

  /// #956 — what the fake answers for an invoice's fingerprint.
  final integrity = <String, String>{};

  /// #804 — settlements requested, in order.
  final List<({String memberId, List<String> invoiceIds})> settlements = [];

  /// The id [settleInvoices] hands back.
  String nextSettlementId = 'INV-2026-9999';

  /// #922 — what the last issue carried, for assertions.
  String lastBuyerReference = '';

  /// #2440 — the correction reason of the last issue, for tests.
  String lastCorrectionReason = '';
  String lastPurchaseOrder = '';

  /// #802 — when the two automatic invoice runs happen.
  BillingRules billingRules = BillingRules.defaults;

  /// The last run and what the runs could not make.
  BillingRunOverview runOverview = BillingRunOverview.none;

  /// The run that issues the business's invoices by itself.
  late final billingRun = DemoBillingRun(this);

  /// Workspaces passed to [sweepBillingInvoices], in order.
  final List<String> billingSweeps = [];

  /// #934 — the status the fake answers with (#2327: else computed).
  WorkspaceStatus? status;
  RepartitionRule repartitionRule = const RepartitionRule();

  /// Tests seed what the server would report missing.
  List<String> invoiceMissing = const [];

  /// Annex attendance rows the fake snapshots on detailed invoices —
  /// tests seed these (the money fake has no reservations access).
  List<InvoiceAttendance> attendanceSeed = [];

  /// invoiceId → reminder instants (0066).
  // The balance at send time stays fixed even after the next payment.
  final reminderAmounts = <(String, int), ({int cents, String currency})>{};
  final invoiceReminders = <String, List<DateTime>>{};

  /// #1913 — invoiceId → reason of its active hold.
  final Map<String, String> dunningHolds = {};

  /// invoiceId → its match (0067). Mirrors the server contract:
  /// resolution/amount/note validation, pending while a validation
  /// policy is simulated, credit note as a ledger credit adjustment.
  final invoiceMatchesStore = <String, InvoiceMatch>{};

  /// #3671 — payment id -> cents its junction rows used.
  final usedPaymentCents = <String, int>{};
  void usePayment(String id, int cents) => usedPaymentCents[id] = (usedPaymentCents[id] ?? 0) + cents;
  int remainingOf(LedgerEntry e) => e.amountCents > (usedPaymentCents[e.id] ?? 0) ? e.amountCents - (usedPaymentCents[e.id] ?? 0) : 0;

  /// The account credits a match made: credit id → the payment and the invoice of that match, as
  /// invoice_match_payments.credit_ledger_id keeps it.
  final creditsMade = <String, ({String paymentId, String invoiceId})>{};

  /// Told of each payment whose part was not approved, with the request that decided it: the bank gives its amount back
  /// to a movement spread over several customers.
  void Function(String paymentId, String requestId)? onPartNotApproved;

  /// The costs and the income booked from movements of the bank, and their taking back, in the order they were written.
  final bankEntries = <BankEntryToPost>[];

  /// The card sales of the till that movements of the bank paid, and their taking back, in the order they were written.
  final cardsPaid = <DemoCardsPaid>[];

  /// The credits moved to another member: credit id → the credit that member got.
  final movedCredits = <String, String>{};

  /// Whether the books of the space are closed on a day; unset, none is.
  bool Function(DateTime day)? booksClosedOn;

  /// Told when the payment a request asked for was confirmed, with the credit it became: a payment on an order then makes
  /// its deposit invoice. Unset, nobody is told.
  Future<void> Function(String eventId, String creditId)? onPaymentCredited;

  /// Told before a payment's credit is taken back at the bank or moved to another customer: the deposit invoice made from
  /// it goes with it. Unset, nobody is told.
  Future<void> Function(String creditId)? onPaymentBack;

  /// #2380 (0657) — invoiceId → one row per payment of its match, oldest
  /// first, as invoice_match_payments keeps them: [InvoiceMatch.paidCents]
  /// is that payment's amount. The aggregate stays [invoiceMatchesStore].
  final invoiceMatchPaymentsStore = <String, List<InvoiceMatch>>{};

  /// The parts in which each credit note was given back, as credit_note_refunds keeps them.
  final creditNoteRefundsStore = <String, List<CreditNoteRefund>>{};

  /// The account credits made by keeping a part of a credit note for the next invoice.
  final keptRefundCredits = <String>{};

  /// When true, a payout of a credit note waits for a second person.
  bool refundPolicyConfigured = false;

  /// From what amount in cents a payout waits, as the rule's min_amount_cents: what was already paid back on the credit
  /// note counts too. Zero: every payout waits.
  int refundPolicyMinCents = 0;

  /// The requests that wait for a second person: workspace and request id, and the event that decides.
  final pendingReceipts = <String, String>{};

  /// What each payout was asked with, by its workspace and request id: the
  /// same id with other content is refused.
  final refundRequests = DemoAnsweredRequests<String>();

  /// When true, matches land PENDING (a validation policy exists).
  bool matchPolicyConfigured = false;

  /// #833 — the month's usage records, keyed by reservation like the
  /// server's table. The fake mirrors the server's rules: a correction
  /// may only be asked for by the member concerned, only once, and only
  /// when there is something to reduce.
  final usageRecords = <UsageRecord>[];
  bool usagePolicyConfigured = false;
  String usageMemberId = 'member-1';
  int nextUsageNumber = 1;
  DemoMoney({FakeEventRepository? events, DateTime Function()? clock})
      : eventRepository = events, clock = clock ?? (() => kTestNow);
  final DateTime Function() clock; // #3292: the Demo's now, for filed returns.

  /// When wired, [recordServiceCharge] also files the pending
  /// service_charge event the real RPC creates (#134), so tests can drive
  /// the record → validate → bill flow through both fakes.
  final FakeEventRepository? eventRepository;

  // Not const: the period follows the pinned test clock, so the screen
  // (which asks for the clock's month) and the fake agree. It used to be
  // the literal '2026-07', which made every bill test pass only during
  // July 2026.
  Statement statement = Statement(
    period: kTestPeriod,
    subscriptionPct: 50,
    feeCents: 15000,
    includedHalfDays: 22,
    openDays: 22,
    usedHalfDays: 24,
    extraHalfDays: 2,
    overageCents: 1600,
    creditsCents: 15000,
    balanceCents: -1600,
  );

  /// Per-period statements (#132); unseeded periods fall back to
  /// [statement] re-labelled with the requested period.
  final statements = <String, Statement>{};

  /// Every period the screen asked for, in order — lets tests assert the
  /// period chevrons change the query (#132).
  final fetchedPeriods = <String>[];

  final ledger = <LedgerEntry>[];
  final recordedPayments = <({
    int amountCents,
    String note,
    PaymentMethod? method,
    DateTime? paidOn,
    String? period,
  })>[];

  /// #512 — when set, [fetchStatement] zeroes any earlier month, like
  /// member_statement does from the member's joined_at.
  String? memberJoinedPeriod;

  /// When set, [fetchMemberAccount] throws it — models a refused RPC
  /// (`not your account`) or a dead network, so a screen's error state
  /// can be exercised.
  Exception? accountFailure;

  /// Online-payment attempts the fake reports for the export (#395).
  final paymentIntents = <PaymentIntent>[];

  /// The refunds, disputes and fees the provider reported about them.
  final paymentReports = <DemoPaymentReport>[];

  /// #828 — the distributions filed; [repartitionPolicyConfigured] makes
  /// them land pending (no ledger rows until a decision), else the
  /// shares book at once as adjustment rows the derived lines pick up.
  final repartitions = <ExpenseRepartition>[];
  bool repartitionPolicyConfigured = false;
  int nextRepartitionNumber = 1;

  // ── e-invoice transmission (0071/0073) ──────────────────────────────

  /// What the fake platform answers. Unconfigured by default, so tests
  /// that do not care never see a Send button.
  EInvoiceGatewayConfig einvoiceGateway = EInvoiceGatewayConfig.notConfigured;

  /// The next submission's outcome, and what was actually posted.
  EInvoiceSubmissionStatus einvoiceOutcome =
      EInvoiceSubmissionStatus.accepted;
  final sentEInvoices = <({
    String invoiceId,
    String fileName,
    int bytes,
    String environment,
    String destination,
  })>[];
  final transmissions = <String, InvoiceTransmission>{};
  final einvoiceConfig = <String, String>{};

  /// Mirrors the migration's default seed: (0,25] Flex-like, (25,50]
  /// Half-like, (50,100] Full-like (#128).
  final feeBands = <FeeBand>[
    const FeeBand(
      id: 'band-1',
      workspaceId: 'ws-1',
      fromPct: 0,
      toPct: 25,
      feeCents: 0,
      overageFeeCents: 1500,
    ),
    const FeeBand(
      id: 'band-2',
      workspaceId: 'ws-1',
      fromPct: 25,
      toPct: 50,
      feeCents: 15000,
      overageFeeCents: 800,
    ),
    const FeeBand(
      id: 'band-3',
      workspaceId: 'ws-1',
      fromPct: 50,
      toPct: 100,
      feeCents: 25000,
      overageFeeCents: 0,
    ),
  ];

  SubscriptionLevels subscriptionLevels = const SubscriptionLevels();

  final services = <ServiceItem>[
    const ServiceItem(
      id: 'service-coffee',
      workspaceId: 'ws-1',
      name: 'Coffee',
      priceCents: 150,
      active: true,
      promotion: ItemPromotion(priceCents: 120), // #4681 on promotion, with no end
      atTill: true,
    ),
    const ServiceItem(
      id: 'service-locker',
      workspaceId: 'ws-1',
      name: 'Locker',
      priceCents: 500,
      active: false,
    ),
    const ServiceItem(
      id: 'service-printing',
      workspaceId: 'ws-1',
      name: 'Printing',
      priceCents: 20,
      active: true,
    ),
    ...demoShopServices('ws-1'), // #4874 the shop's goods, at their registry prices
  ];

  /// The workspace's rates (0072); empty models a workspace that has not
  /// turned VAT on — which is every workspace before this migration.
  List<VatRate> vatRates = [];

  /// What the rates were before they were edited: a part paid in advance keeps the rate it was paid with.
  final List<DemoFormerPercent> formerVatPercents = [];

  /// The rates of the businesses made in the Demo, by their id: such a business starts with its own country's, and
  /// leaves those of the business beside it as they are.
  final Map<String, List<VatRate>> vatRatesOfCreated = {};

  /// The rates that were taken off the list of a business, by its id, as the server keeps them: one that is added again is
  /// the one it was.
  final Map<String, List<VatRate>> vatRatesOff = {};

  /// The functions of the business, asked before something new is written; the Demo wires it once the space is seeded, a
  /// test that wires none has every function.
  DemoMoneyFunctions? functions;

  /// Gives the business [workspaceId] made in the Demo the [rates] it starts with.
  Future<void> keepRatesOfCreated(String workspaceId, List<VatRate> rates) {
    vatRatesOfCreated[workspaceId] = const [];
    return taxReporting.setVatRates(workspaceId, rates);
  }

  /// Captured like [recordedPayments]: the real RPC only creates a pending
  /// event — nothing hits [ledger] until confirmation.
  final recordedServiceCharges = <({
    String workspaceId,
    String subjectMemberId,
    String serviceId,
    int quantity,
    String? period,
  })>[];

  final submittedExpenses = <({
    int amountCents,
    String category,
    String description,
    Map<String, Object?>? supply,
  })>[];

  /// #2357 — the VAT each submitted expense carried, in order.
  final submittedExpenseVat = <Map<String, Object?>?>[];

  /// #2357 — the VAT each schedule's occurrences carry.
  final expenseScheduleVat = <String, Map<String, Object?>?>{};
  /// The supplier each schedule was told it pays (schedule id → supplier id).
  final expenseScheduleSuppliers = <String, String?>{};

  /// #767 — seeded schedules/occurrences; the fake mirrors the server's
  /// two-lane rule: matching amount → added, deviation → needs a reason
  /// and goes pending; a rejected one resends the same way.
  final expenseSchedules = <ExpenseSchedule>[];

  /// The periods of the contracts the business pays, as the commitments page lists them; the space's own page once
  /// its stores are open.
  FakeLeaseCommitmentRepository contractPeriods = FakeLeaseCommitmentRepository();
  final expenseOccurrences = <ExpenseOccurrence>[];
  final createdSchedules =
      <({String title, int amountCents, ScheduleUnit unit, int every,
         int? repeatCount, DateTime? endsOn})>[];
  final confirmedOccurrences =
      <({String occurrenceId, int amountCents, String reason})>[];
  int sweptSchedules = 0;

  /// Owner-defined packages; seeded with one 5-day pack by default.
  final packages = <Package>[demoDayPack];

  /// (workspaceId, packageId) of buy_package calls.
  final boughtPackages = <(String, String)>[];

  /// Providers the fake deployment offers; empty models "not configured".
  List<PaymentProvider> paymentProviders = [PaymentProvider.paypal];

  /// Per-provider missing env vars reported by the config probe.
  Map<String, List<String>> paymentMissing = const {};

  /// (provider, amountCents) of createPaymentOrder calls.
  final paymentOrders = <(PaymentProvider, int)>[];

  /// Approval URL the fake returns; null models an unconfigured provider.
  Uri? paymentApprovalUrl;

  /// Per-provider server config the owner UI reads back.
  final Map<PaymentProvider, PaymentProviderStatus> paymentStatus = {};
  /// (provider, config) of setPaymentCredentials calls.
  final savedPaymentConfigs = <(PaymentProvider, Map<String, String>)>[];
  final clearedProviders = <PaymentProvider>[];

  /// What [recordServiceCharge] and [buyPackage] stamp when the item has no
  /// rate of its own — the fake's `workspace_default_vat_percent`.
  double get defaultVatPercent => vatRates
      .where((r) => r.active && r.isDefault)
      .map((r) => r.percent)
      .firstOrNull ??
      0;

  /// #2585 C2 — the demo's receipts: `workspaceId|requestId` → invoice id,
  /// written with the invoice like the server's same-transaction receipt.
  final invoiceReceipts = <String, String>{};

  /// #2591 — one demo adapter per money port, all over this one store; the
  /// demo wires each port to its own adapter, the tests keep this facade.
  late final invoiceQueries = DemoInvoiceQueries(this);
  late final accountQueries = DemoMemberAccountQueries(this);
  @override
  late final accountCommands = DemoMemberAccountCommands(this);
  late final reportTemplates = DemoReportTemplates(this);
  late final invoiceCommands = DemoInvoiceCommands(this);
  late final standaloneInvoiceCommands = DemoStandaloneInvoiceCommands(this); // #4165
  late final taxReporting = DemoTaxReporting(this);
  late final commercialTerms = DemoCommercialTerms(this);
  late final useCatalogue = DemoUseCatalogue(this); // #4718
  late final expenses = DemoExpenses(this);
  late final accountingSource = DemoAccountingSource(this);
  late final dunning = DemoDunning(this);
  late final billing = DemoBillingRules(this);
  late final numbering = DemoDocumentNumbering(this);
  @override
  late final paymentGateway = DemoPaymentGateway(this);
  late final eInvoices = DemoEInvoiceTransmissions(this);
  late final seeds = DemoMoneySeeds(this);

  List<InvoiceLine> derivedLines(String memberId, String period) => invoiceQueries.derivedLines(memberId, period);

  String seedPayment(String memberId, int amountCents, {String description = '', String? period}) => seeds.seedPayment(memberId, amountCents, description: description, period: period);

  String seedCreditNote(String memberId, int amountCents, {String description = 'Credit note', String? period}) => seeds.seedCreditNote(memberId, amountCents, description: description, period: period);
  UsageRecord seedUsage({required int reservedMinutes, int? actualMinutes, String memberId = 'member-1', String period = '2026-08', String space = 'Desk A1'}) => seeds.seedUsage(reservedMinutes: reservedMinutes, actualMinutes: actualMinutes, memberId: memberId, period: period, space: space);


}
