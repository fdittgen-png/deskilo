// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;

import '../../../features/events/domain/workspace_event.dart';
import '../../../features/money/domain/book_chart.dart';
import '../../../features/money/domain/book_profile_repository.dart';
import '../../../features/money/domain/posting_rules.dart';
import '../../../features/money/domain/posting_rules_acquisitions.dart';
import '../../../features/money/domain/posting_rules_purchases.dart';
import '../../../features/money/domain/purchase.dart';
import '../../../features/money/domain/retention_hold.dart';
import '../../../features/money/domain/vat_input.dart';
import '../../time/calendar_days.dart';
import '../../time/workspace_time.dart';
import '../../vat/retention.dart';
import '../../vat/tax_reference_active.dart';
import 'demo_bank_domain.dart' show BankOwnAccount, bankEntryPostingsOf;
import 'demo_money.dart';
import 'money/demo_book_matches.dart' show demoBooksOf;
import 'purchase_exchange_rates.dart';
import 'purchase_repository.dart';
import 'purchases/demo_purchase_tax.dart';

/// #1869 — book profiles in memory, with the server's revision rule:
/// a save names the revision it read (0 for a new version).
/// The tax reference the demo data is stated on: the installation's own (the
/// demo has no workspace context to read it from while it is seeded).
TaxReferenceSet demoTaxReference() => ActiveTaxReference.current;

/// The day the demo data is stated on: the installed workspace zone's, as
/// for the tax reference there is no context to read it from while seeding.
DateTime demoDayOf(DateTime instant) => WorkspaceTime.dateOf(instant);

class FakeBookProfileRepository implements BookProfileRepository {
  FakeBookProfileRepository({this.money, this.purchases, this.country = 'FR'}) {
    if ((money, purchases) case (final m?, final FakePurchaseRepository p)) wireDemoInputVat(m, p, country);
  }

  /// #2365 — the demo's invoices and matches the books are posted from; none
  /// in tests that only read profiles and charts.
  final DemoMoney? money;

  /// The demo's supplier bills and what was paid on them (0519).
  final PurchaseRepository? purchases;

  /// The issuer's country, whose rate rows name the groups.
  final String country;

  final List<BookProfile> profiles = [];

  /// Every profile handed to [saveBookProfile], in order.
  final List<BookProfile> saves = [];

  @override
  Future<List<BookProfile>> fetchBookProfiles(String workspaceId) async => [
    for (final p in profiles)
      if (p.workspaceId == workspaceId) p,
  ];

  @override
  Future<BookProfile?> saveBookProfile(BookProfile p) async {
    saves.add(p);
    final i = profiles.indexWhere(
      (x) =>
          x.issuerSiteId == p.issuerSiteId &&
          x.effectiveFrom == p.effectiveFrom,
    );
    final current = i < 0 ? 0 : profiles[i].revision;
    if (p.revision != current) return null;
    final saved = BookProfile(
      id: i < 0 ? 'book-${profiles.length + 1}' : profiles[i].id,
      workspaceId: p.workspaceId,
      issuerSiteId: p.issuerSiteId,
      authority: p.authority,
      externalSystem: p.externalSystem.trim(),
      functionalCurrency: p.functionalCurrency,
      fiscalYearStartMonth: p.fiscalYearStartMonth,
      fiscalYearStartDay: p.fiscalYearStartDay,
      basis: p.basis,
      effectiveFrom: p.effectiveFrom,
      revision: current + 1,
    );
    if (i < 0) {
      profiles.add(saved);
    } else {
      profiles[i] = saved;
    }
    return saved;
  }

  final List<BookAccount> accounts = [];
  final List<BookMapping> mappings = [];

  @override
  Future<({List<BookAccount> accounts, List<BookMapping> mappings})>
  fetchBookChart(String workspaceId) async => (
    accounts: [
      for (final a in accounts)
        if (a.workspaceId == workspaceId) a,
    ],
    mappings: [
      for (final m in mappings)
        if (m.workspaceId == workspaceId) m,
    ],
  );

  /// The account the owner's own money goes to on [day] in the books of the site [siteId], by the rules of
  /// own_money_account_v1: none is asked for where another system keeps the books, none is named while nobody chose one.
  Future<BankOwnAccount> ownMoneyAccount(
    String workspaceId,
    String? siteId, {
    required bool isMoneyIn,
    required DateTime day,
  }) async {
    final inForce = [
      for (final p in await fetchBookProfiles(workspaceId))
        if (p.issuerSiteId == siteId && !p.effectiveFrom.isAfter(day)) p,
    ]..sort((a, b) => b.effectiveFrom.compareTo(a.effectiveFrom));
    if (siteId == null || inForce.firstOrNull?.authority == BookAuthority.externalBook) {
      return const BankOwnAccount(asked: false);
    }
    final (:accounts, :mappings) = await fetchBookChart(workspaceId);
    final code = PostingBook(accounts: accounts, mappings: mappings, issuerSiteId: siteId)
        .code(BookRole.ownMoney, day, qualifier: isMoneyIn ? 'in' : 'out');
    final account = accounts.where((a) => a.issuerSiteId == siteId && a.code == code).firstOrNull;
    return BankOwnAccount(asked: true, code: account?.code ?? '', name: account?.name ?? '');
  }

  @override
  Future<BookAccount?> saveBookAccount(BookAccount a) async {
    final i = a.id.isEmpty ? -1 : accounts.indexWhere((x) => x.id == a.id);
    final current = i < 0 ? 0 : accounts[i].revision;
    if (a.revision != current) return null;
    // #4645 -- as the server (0338): one code per issuer; a mapped account keeps its code, type and posting flag
    if (accounts.any((x) => x.issuerSiteId == a.issuerSiteId && x.code == a.code && x.id != a.id)) {
      throw const BookChartRefused(BookChartRefusal.codeTaken);
    }
    if (i >= 0 &&
        mappings.any((m) => m.accountId == a.id) &&
        (accounts[i].code != a.code || accounts[i].type != a.type || accounts[i].isPosting != a.isPosting)) {
      throw const BookChartRefused(BookChartRefusal.inUse);
    }
    final saved = BookAccount(
      id: i < 0 ? 'acc-${accounts.length + 1}' : a.id,
      workspaceId: a.workspaceId,
      issuerSiteId: a.issuerSiteId,
      code: a.code,
      name: a.name.trim(),
      type: a.type,
      isPosting: a.isPosting,
      origin: a.origin,
      revision: current + 1,
    );
    if (i < 0) {
      accounts.add(saved);
    } else {
      accounts[i] = saved;
    }
    return saved;
  }

  @override
  Future<bool> deleteBookAccount(BookAccount a) async {
    final held = accounts.where((x) => x.id == a.id).firstOrNull;
    if (held == null || held.revision != a.revision) return false;
    if (mappings.any((m) => m.accountId == a.id)) throw const BookChartRefused(BookChartRefusal.inUse);
    accounts.remove(held);
    return true;
  }

  @override
  Future<BookMapping?> saveBookMapping({
    required String workspaceId,
    required String issuerSiteId,
    required BookRole role,
    required String accountId,
    required DateTime effectiveFrom,
    required int expectedRevision,
    String? qualifier,
  }) async {
    final i = mappings.indexWhere(
      (m) =>
          m.issuerSiteId == issuerSiteId &&
          m.role == role &&
          m.qualifier == qualifier &&
          m.effectiveFrom == effectiveFrom,
    );
    final current = i < 0 ? 0 : mappings[i].revision;
    if (expectedRevision != current) return null;
    final saved = BookMapping(
      id: i < 0 ? 'map-${mappings.length + 1}' : mappings[i].id,
      workspaceId: workspaceId,
      issuerSiteId: issuerSiteId,
      role: role,
      qualifier: qualifier,
      accountId: accountId,
      effectiveFrom: effectiveFrom,
      revision: current + 1,
    );
    if (i < 0) {
      mappings.add(saved);
    } else {
      mappings[i] = saved;
    }
    return saved;
  }

  /// #2365 — the same rules as the server (`posting_rules.dart`,
  /// `posting_rules_purchases.dart`), over the demo's documents of the period.
  @override
  Future<PostingSet> fetchPostings(
    String workspaceId,
    String issuerSiteId,
    DateTime from,
    DateTime to,
  ) async {
    final m = money;
    if (m == null) return const PostingSet([], []);
    final chart = await fetchBookChart(workspaceId);
    final book = PostingBook(
      accounts: chart.accounts,
      mappings: chart.mappings,
      issuerSiteId: issuerSiteId,
    );
    bool inPeriod(DateTime day) => !day.isBefore(from) && !day.isAfter(to);
    final p = purchases;
    // The space's own currency: dollars in New York, pounds in London.
    final functionalCurrency =
        p is FakePurchaseRepository
        ? p.functionalCurrency
        : DemoPurchaseExchangeRates.spaceCurrency;
    final details = p == null
        ? const <PurchaseDetail>[]
        : [
            for (final s in await p.fetchPurchases(workspaceId))
              if (p is FakePurchaseRepository)
                p.document(workspaceId, s.id)
              else
                await p.fetchDetail(workspaceId, s.id),
          ];
    // A purchase in another currency is booked at its recorded rate, as the
    // server books it.
    final rates = <String, FxRate>{
      for (final d in details)
        if (await p!.fetchExchangeRate(workspaceId, d.summary.id) case final r?)
          d.summary.id: r.fxRate,
    };
    final bought = [
      for (final x in purchasePostingsOf(
        purchases: details,
        book: book,
        groupOf: (percent) =>
            ActiveTaxReference.current.groupOfRate(country, percent, 'S'),
        functional: functionalCurrency,
        rates: rates,
      ))
        if (inPeriod(x.date)) x,
    ];
    // As the server does: every payment stands in the period of its own day, whatever day its invoice has, and the
    // payments of a grouping with the invoices they pay.
    final books = demoBooksOf(m, await m.invoiceQueries.fetchInvoices(workspaceId));
    final sold = [
      for (final x in postingsOf(
        invoices: books.invoices,
        matches: books.matches,
        book: book,
        groupOf: (t) => ActiveTaxReference.current.groupOfRate(country, t.percent, t.category),
      ).postings)
        if (inPeriod(x.date)) x,
    ];
    // #3152 — the acquisition tax of a service bought abroad, from the
    // confirmed expenses that carry `vat.acquisition`, as the server books
    // it (0622) on the expense's tax point.
    final acquired = acquisitionPostingsOf(
      acquisitions: [
        for (final e in m.eventRepository?.events ?? const <WorkspaceEvent>[])
          if (e.workspaceId == workspaceId &&
              e.type == EventType.expense &&
              e.status == EventStatus.confirmed &&
              e.decidedAt != null &&
              inPeriod(e.decidedAt!) &&
              e.payload['vat'] is Map &&
              (e.payload['vat'] as Map)['acquisition'] == true)
            _acquisition(e, functionalCurrency),
      ],
      book: book,
      groupOf: (percent) => ActiveTaxReference.current
          .groupOfRate(country, percent.toDouble(), 'S'),
    );
    // The costs and the income booked from the bank, each on its own day.
    final banked = bankEntryPostingsOf(
      entries: [for (final e in m.bankEntries) if (inPeriod(e.day)) e],
      book: book,
      groupOf: (percent) => ActiveTaxReference.current.groupOfRate(country, percent.toDouble(), 'S'),
    );
    return PostingSet(
      [
        ...sold,
        ...bought,
        ...acquired,
        ...banked,
        ..._fromTill(m, book).where((x) => inPeriod(x.date)),
        ...?m.till()
            ?.cardPostings(m.cardsPaid, (code: book.code, goodsRole: book.goodsRole))
            .where((x) => inPeriod(x.date)),
      ]..sort(comparePostings),
      book.blockers,
    );
  }

  /// The closed days of the till, and the corrections of their sales; what the bank paid of them is read beside it.
  List<Posting> _fromTill(DemoMoney m, PostingBook book) =>
      m.till()?.postings(
        (code: book.code, goodsRole: book.goodsRole),
        (percent) => ActiveTaxReference.current.groupOfRate(country, percent.toDouble(), 'S'),
      ) ??
      const [];

  /// #2376 — the demo's invoices name their member; its purchases none.
  @override
  Future<Map<String, PostingParty>> fetchPostingParties(
    String workspaceId,
    List<String> documentIds,
  ) async {
    final m = money;
    if (m == null) return const {};
    final wanted = documentIds.toSet();
    return {
      for (final i in await m.invoiceQueries.fetchInvoices(workspaceId))
        if (wanted.contains(i.id))
          i.id: PostingParty(
            kind: 'member',
            number: i.memberId,
            name: i.memberName,
          ),
    };
  }
}

/// #2571 — Retention holds in memory, released as the server releases them: the
/// row stays, with when and why.
class FakeRetentionHoldRepository implements RetentionHoldRepository {
  FakeRetentionHoldRepository({required this.now});

  /// The session's clock: a hold is placed and released at its time.
  final DateTime Function() now;

  final List<RetentionHold> holds = [];

  @override
  Future<List<RetentionHold>> fetchHolds(String workspaceId) async => [
    for (final h in holds)
      if (h.workspaceId == workspaceId && h.active) h,
    for (final h in holds)
      if (h.workspaceId == workspaceId && !h.active) h,
  ];

  @override
  Future<RetentionHold> placeHold({
    required String workspaceId,
    String? issuerSiteId,
    String? docClass,
    required String reason,
    String? policyId,
  }) async {
    final hold = RetentionHold(
      id: 'hold-${holds.length + 1}',
      workspaceId: workspaceId,
      issuerSiteId: issuerSiteId,
      docClass: docClass,
      reason: reason.trim(),
      placedAt: now(),
      policyId: policyId,
    );
    holds.add(hold);
    return hold;
  }

  @override
  Future<RetentionHold> releaseHold(String holdId, String reason) async {
    final i = holds.indexWhere((h) => h.id == holdId && h.active);
    if (i < 0) throw StateError('no active hold $holdId');
    final h = holds[i];
    return holds[i] = RetentionHold(
      id: h.id,
      workspaceId: h.workspaceId,
      issuerSiteId: h.issuerSiteId,
      docClass: h.docClass,
      reason: h.reason,
      placedAt: h.placedAt,
      releasedAt: now(),
      releaseReason: reason.trim(),
    );
  }
}

/// #2571 — the demo space's holds: one in place over its books, one
/// released, so the retention dialog shows both states.
FakeRetentionHoldRepository seedDemoRetentionHolds(String workspaceId, DateTime today) {
  final repo = FakeRetentionHoldRepository(now: () => today);
  repo.holds
    ..add(RetentionHold(
      id: 'hold-demo-audit',
      workspaceId: workspaceId,
      docClass: 'books',
      reason: 'Tax audit of the last two fiscal years',
      placedAt: addCalendarDays(today, -30),
    ))
    ..add(RetentionHold(
      id: 'hold-demo-dispute',
      workspaceId: workspaceId,
      reason: 'Dispute with a former member',
      placedAt: addCalendarDays(today, -200),
      releasedAt: addCalendarDays(today, -60),
      releaseReason: 'Settled out of court',
    ));
  return repo;
}

/// The class of record the books are kept under.
const _booksClass = 'books';

/// #2571 — what the demo's books are under when the space is reset, as
/// `retention_assess_records` answers (JSON), or null when they may go: the
/// latest ledger row's clock under the space's books rule, or a hold.
String? demoBooksKept(
  String workspaceId,
  String country, {
  required List<LedgerEntry> ledger,
  required FakeRetentionHoldRepository holds,
  required DateTime today,
}) {
  if (ledger.isEmpty) return null;
  final latest = ledger.map((e) => e.createdAt).reduce((a, b) => a.isAfter(b) ? a : b);
  final rule = retentionRules(country).where((r) => r.docClass == _booksClass).firstOrNull;
  final held = [
    for (final h in holds.holds)
      if (h.workspaceId == workspaceId && h.active && (h.docClass == null || h.docClass == _booksClass))
        {'reason': h.reason},
  ];
  final until = rule == null ? null : retentionRuleUntil(rule, latest);
  final running = until != null && until.isAfter(today);
  if (held.isEmpty && !running && (rule?.confirmed ?? false)) return null;
  return jsonEncode({
    'disposition': held.isNotEmpty || running ? 'retain' : 'review_required',
    'retain_until': until == null ? null : isoDay(until),
    'indefinite': held.isNotEmpty,
    'rule': rule == null ? null : {'source': rule.source},
    'holds': held,
    'reasons': [if (rule == null) 'no_rule' else if (!rule.confirmed) 'unconfirmed'],
  });
}

/// An expense bought abroad as the return reads it: its amount is the base,
/// the tax owed and the deductible share split as `vat_acquisition_split`.
VatAcquisition _acquisition(WorkspaceEvent e, String currency) {
  final vat = (e.payload['vat'] as Map).cast<String, Object?>();
  final percent = (vat['percent'] as num? ?? 0).toDouble();
  final split = vatAcquisitionSplit(
    (e.payload['amount_cents'] as num? ?? 0).toInt(),
    percent,
    (vat['deductible_pct'] as num? ?? 100).toDouble(),
  );
  final day = e.decidedAt!;
  return (
    expenseId: e.id,
    day: DateTime(day.year, day.month, day.day),
    percent: percent,
    currency: currency,
    taxOwedCents: split.taxCents,
    deductibleCents: split.deductibleCents,
  );
}
