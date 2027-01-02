// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- the in-memory customer quotes the Demo and the widget tests
// read, with the server's own rules: a draft has no amounts but its number
// (#4996), a send freezes the revision (its amounts worked out at the Demo
// seller's tax rate), an amendment is another revision, a stale
// version is refused. Nothing here is a second tax engine: the Demo seller has
// one rate, and the real issuer computes every real amount.
//
// #4718 -- the repository is a thin facade: the state and the tests' switches live in DemoQuoteBook, which it
// extends; the seeds, the drafting, the decisions and the conversion are units under quotes/.
import 'dart:convert';
import 'demo_answered_requests.dart';
import 'fake_customer_orders.dart' show DemoQuoteForOrder;
import 'quotes/demo_quote_book.dart';
import 'quotes/demo_quote_conversion.dart';
import 'quotes/demo_quote_decisions.dart';
import 'quotes/demo_quote_deposits.dart';
import 'quotes/demo_quote_drafting.dart';
import 'quotes/demo_quote_seeds.dart';
import 'quotes/demo_quote_set_aside.dart';
import 'quotes/demo_quotes_domain.dart';

class FakeCustomerQuoteRepository extends DemoQuoteBook
    implements CustomerQuoteRepository {
  FakeCustomerQuoteRepository({
    super.mayIssue,
    super.vatPercent,
    super.currency,
    required super.clock,
    super.drawNumber,
  });

  late final _seeds = DemoQuoteSeeds(this);
  late final _drafting = DemoQuoteDrafting(this);
  late final _decisions = DemoQuoteDecisions(this);

  /// The new quotes, by the request that made each.
  final _madeBy = DemoAnsweredRequests<QuoteSaved>();

  late final _conversion = DemoQuoteConversion(this);

  /// The deposits of these quotes, asked and issued through the space's money.
  late final deposits = DemoQuoteDeposits(this);

  late final _settingAside = DemoQuoteSettingAside(
    this,
    depositDraftOf: deposits.draftOf,
    forgetDepositDraft: deposits.forgetDraft,
  );

  /// #4623 SO2 -- what an order takes from the accepted quote [quoteId]: null unless it is accepted and not invoiced.
  DemoQuoteForOrder? forOrder(String workspaceId, String quoteId) =>
      _decisions.forOrder(workspaceId, quoteId);

  /// How the goods of the accepted quote [quoteId] change hands and where they go, and the charges it does without, as its
  /// accepted revision says.
  Map<String, Object?> handoverOf(String workspaceId, String quoteId) => _decisions.handoverOf(workspaceId, quoteId);

  /// #4623 SO3 -- the order of [quoteId] was invoiced: the quote is converted, its one initial invoice that one.
  void convertedByOrder(
    String workspaceId,
    String quoteId,
    ({String id, String? number}) invoice,
  ) => _decisions.convertedByOrder(workspaceId, quoteId, invoice);

  /// Seeds a sent quote (revision 1) for [subjectId].
  void seedSent(
    String workspaceId, {
    required String subjectId,
    required List<StandaloneLine> lines,
    required DateTime issuedOn,
    required DateTime validUntil,
    // the notes of the first revision, and each later sent revision's lines
    ({String notes, List<List<StandaloneLine>> amendments}) extras = (
      notes: '',
      amendments: const [],
    ),
  }) => _seeds.sent(
    workspaceId,
    subjectId: subjectId,
    lines: lines,
    issuedOn: issuedOn,
    validUntil: validUntil,
    extras: extras,
  );

  /// Marks the seeded quote [index] (0-based, in seed order) as accepted by the issuer.
  void seedAccepted(
    String workspaceId,
    int index, {
    required DateTime decidedOn,
    String source = 'email',
  }) =>
      _seeds.accepted(workspaceId, index, decidedOn: decidedOn, source: source);

  void seedDeclined(String workspaceId, {required DateTime decidedOn}) {
    final quote = of(workspaceId).last;
    _decisions.record(workspaceId, quote.id, QuoteDecisionInput(
      accepted: false,
      revision: quote.revisions.last.revision,
      decidedOn: decidedOn,
      source: 'email',
      evidence: 'Project postponed by customer',
    ));
  }

  /// The id of the seeded quote [index] (0-based, in seed order).
  String seededId(String workspaceId, int index) => of(workspaceId)[index].id;

  /// The drafts of [subjectId], by id: what goes with them when two records are joined.
  List<String> draftsOf(String workspaceId, String subjectId) => [
    for (final q in of(workspaceId))
      if (q.subjectId == subjectId && q.status == QuoteStatus.draft) q.id,
  ];

  /// Writes the draft [id] for the customer [subjectId].
  void moveDraft(String workspaceId, String id, String subjectId) => of(workspaceId).byId(id)?.subjectId = subjectId;

  /// How the quote [id] stands: its state and how often it was written.
  String draftStands(String workspaceId, String id) {
    final q = of(workspaceId).byId(id);
    return q == null ? '' : '${q.status.name} ${[for (final r in q.revisions) r.version].join(' ')}';
  }

  /// Whether [subjectId] was sent a quote that is still theirs to take, or took one that is not invoiced yet.
  bool offered(String workspaceId, String subjectId) => of(workspaceId).any(
    (q) => q.subjectId == subjectId && (q.status == QuoteStatus.sent || q.status == QuoteStatus.accepted),
  );

  /// Seeds a draft (never sent) for [subjectId].
  void seedDraft(
    String workspaceId, {
    required String subjectId,
    required List<StandaloneLine> lines,
    required DateTime issuedOn,
    required DateTime validUntil,
    String? termsProfileId,
  }) => _seeds.draft(
    workspaceId,
    subjectId: subjectId,
    lines: lines,
    issuedOn: issuedOn,
    validUntil: validUntil,
    termsProfileId: termsProfileId,
  );

  /// Whether the business [workspaceId] has sent a quote, whatever became of it: the first goal "quote" of the guide.
  Future<bool> hasSent(String workspaceId) async =>
      (await quotes(workspaceId)).any((quote) => quote.status != QuoteStatus.draft);

  @override
  Future<SalesListPage<CustomerQuoteRow>> quotesPage(
    String workspaceId,
    SalesListQuery query, {
    Map<String, Object?>? after,
    int limit = salesListPageSize,
    SalesListKnown known = nothingKnown,
    bool fresh = true,
  }) async {
    pagesAsked.add((query: query, after: after, limit: limit));
    return quotePageOf(await quotes(workspaceId), query, after: after, limit: limit, known: known);
  }

  /// The questions the list asked, in their order.
  final List<({SalesListQuery query, Map<String, Object?>? after, int limit})> pagesAsked = [];

  @override
  Future<List<CustomerQuote>> quotes(String workspaceId) async {
    check('quotes');
    return [for (final q in of(workspaceId).reversed) view(workspaceId, q)];
  }

  @override
  Future<CustomerQuote> quote(String workspaceId, String quoteId) async {
    check('quote');
    return view(workspaceId, find(workspaceId, quoteId));
  }

  @override
  Future<QuoteSaved> saveDraft(
    String workspaceId, {
    required QuoteDraftInput input,
    String? quoteId,
    int? expectedVersion,
  }) async {
    check('saveDraft', write: true);
    final id = quoteId == null ? input.requestId : null;
    final content = (workspaceId, jsonEncode(input.toWire()));
    if (id != null) {
      if (_madeBy.answerTo(id, content) case final had?) return had;
    }
    final saved = await _drafting.save(
      workspaceId,
      input,
      quoteId: quoteId,
      expectedVersion: expectedVersion,
    );
    return id == null ? saved : _madeBy.keep(id, content, saved);
  }

  @override
  Future<QuoteSaved> amend(String workspaceId, String quoteId) async {
    check('amend', write: true);
    return _drafting.amend(workspaceId, quoteId);
  }

  @override
  Future<QuoteSent> send(
    String workspaceId,
    String quoteId, {
    required int revision,
    required int version,
  }) async {
    check('send', write: true);
    return _drafting.send(
      workspaceId,
      quoteId,
      revision: revision,
      version: version,
    );
  }

  @override
  Future<void> recordDecision(
    String workspaceId,
    String quoteId,
    QuoteDecisionInput decision,
  ) async {
    check('recordDecision', write: true);
    _decisions.record(workspaceId, quoteId, decision);
  }

  @override
  Future<QuoteConversionPrep> prepareConversion(
    String workspaceId,
    String quoteId, {
    required DateTime serviceDate,
    required DateTime dueOn,
  }) async {
    check('prepareConversion', write: true);
    return _conversion.prepare(
      workspaceId,
      quoteId,
      serviceDate: serviceDate,
      dueOn: dueOn,
    );
  }

  @override
  Future<QuoteConverted> convert(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async {
    check('convert', write: true);
    return _conversion.convert(
      workspaceId,
      quoteId,
      draftRevision: draftRevision,
      requestId: requestId,
      reviewedDigest: reviewedDigest,
    );
  }

  @override
  Future<void> cancel(String workspaceId, String quoteId) async {
    check('cancel', write: true);
    _drafting.cancel(workspaceId, quoteId);
  }

  @override
  Future<void> setAside(String workspaceId, String quoteId, {required String reason, required bool dropDrafts}) async {
    check(dropDrafts ? 'setAside with drafts' : 'setAside', write: true);
    await _settingAside.setAside(workspaceId, quoteId, reason, dropDrafts: dropDrafts);
  }

  @override
  Future<void> discardDraft(String workspaceId, String quoteId) async {
    check('discardDraft', write: true);
    _drafting.discard(workspaceId, quoteId);
  }
}

/// How many quotes of a business there are in all, and how many wait with their customer.
Future<({int all, int sent})> demoQuoteCounts(CustomerQuoteRepository quotes, String workspaceId) async {
  final page = await quotes.quotesPage(workspaceId, const SalesListQuery(), limit: 1);
  return (all: page.matched, sent: page.counts[QuoteStatus.sent.name] ?? 0);
}
