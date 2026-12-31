// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 / #4718 -- the state of the Demo's customer quotes: each space's quotes, the numbers they take, and the
// switches the widget tests turn (who may issue, a failure the next call raises, the calls made, the order a quote
// became). The units read and write it; the repository extends it, so the tests' fields stay where they were.
import '../../demo_table.dart';
import '../demo_document_charges.dart';
import '../demo_document_handover.dart' show DemoDocumentHandover, demoHandoverSent;
import '../fake_customer_orders.dart' show DemoOrderOfQuote;
import '../money/demo_standalone_invoice_commands.dart';
import '../money/standalone/demo_goods_abroad.dart';
import 'demo_frozen_line.dart';
import 'demo_quote_records.dart';
import 'demo_quote_rules.dart';
import 'demo_quotes_domain.dart';

class DemoQuoteBook {
  DemoQuoteBook({
    this.mayIssue = _always,
    this.vatPercent = 20,
    this.currency = 'EUR',
    required DateTime Function() clock,
    this.drawNumber,
  }) : now = clock;

  /// #4996 -- the next number of a series of the space (`demoDrawNumber`), as the series page previews it; unset (the
  /// money-less widget tests), the book counts its own.
  final String Function(String journal)? drawNumber;

  static bool _always() => true;

  /// Whether the signed-in person holds the right to issue invoices.
  bool Function() mayIssue;

  /// The Demo seller's one VAT rate, the percent every net line is taxed at.
  final int vatPercent;
  final String currency;

  /// #4168 — when set, a conversion issues the REAL invoice into the space's money.
  StandaloneInvoiceCommands? invoicing;

  /// #4855 -- the category a line a space sells to a subject takes (DemoLineTax.categoryOf); '' taxes it at the rate.
  String Function(String workspaceId, String subjectId, String supply)
  vatCategoryOf = _taxed;
  static String _taxed(String _, String _, String _) => '';

  /// #4291 — how long a quote stays valid: the business's settings, else the default.
  QuoteValidity Function() validity = () => const QuoteValidity();

  /// The configured prices of the space; unset (the widget tests), nothing is configured and a price stays as sent.
  LinePriceReader? linePrices;

  /// How the goods of the space's documents change hands; unset (the widget tests), a header is kept as it is sent.
  DemoDocumentHandover? handover;

  /// What is said of goods that cross a border; unset (the widget tests), nothing is asked about them.
  DemoGoodsAbroad? abroad;

  /// The revision [rev] of [q] as the answer about its goods reads it.
  static DemoGoodsRevision goodsOf(DemoQuote q, DemoQuoteRevision rev) =>
      (subjectId: q.subjectId, header: rev.header.toWire(), lines: rev.lines, quoteId: q.id, orderId: null);

  /// The quote [id] of any space as the answer reads it: its last revision, or with [inForce] the one an invoice is made from.
  DemoGoodsRevision? goodsById(String id, {required bool inForce}) {
    for (final quotes in _byWorkspace.values) {
      final q = quotes.byId(id);
      if (q == null) continue;
      final accepted = q.decision?.revision;
      final rev = !inForce
          ? q.revisions.lastOrNull
          : q.revisions.where((r) => r.sent && r.revision == accepted).lastOrNull ??
                q.revisions.where((r) => r.sent).lastOrNull;
      return rev == null ? null : goodsOf(q, rev);
    }
    return null;
  }

  /// The delivery charges of the space's documents; unset (the widget tests), a charge is kept as it is sent.
  DemoDocumentCharges? charges;

  /// The header a save of a quote of [subjectId] leaves: the day sent, else the one [stored], and the way of handing over
  /// merged key by key over a new quote's default ([isNew]), with the addresses it keeps.
  QuoteHeader headerStored(
    String workspaceId,
    String subjectId,
    QuoteHeader? sent,
    QuoteHeader stored, {
    required bool isNew,
  }) {
    Never refuse(String fact) => throw QuoteRefusal(QuoteRefusalKind.incomplete, missing: [fact]);
    final wire = sent?.handover.toWire() ?? const <String, Object?>{};
    final merged = {
      ...stored.handover.toWire(),
      if (isNew) ...?handover?.defaults(),
      ...demoHandoverSent(handover?.vatIdChecked(workspaceId, subjectId, wire, refuse: refuse) ?? wire),
    };
    final kept = handover?.stored(
      workspaceId,
      subjectId,
      merged,
      refuse: refuse,
    );
    return QuoteHeader(
      requestedOn: (sent ?? stored).requestedOn,
      chargesDeclined: sent?.chargesDeclined ?? stored.chargesDeclined,
      handover: DocumentHandover({...kept ?? merged}..removeWhere((_, v) => v == null)),
    );
  }

  /// The Demo's clock.
  final DateTime Function() now;

  final Map<String, DemoTable<DemoQuote>> _byWorkspace = {};
  int _next = 1;
  int _reference = 1;
  int _line = 1;
  int _invoice = 900;

  /// An error the next call raises, once.
  Object? failNext;

  /// The calls the screens made, for tests.
  final List<String> calls = [];

  /// #4623 SO2 -- the order made from a quote, as the space's orders name it (none until one is made).
  DemoOrderOfQuote? Function(String workspaceId, String quoteId) orderOf = (
    _,
    _,
  ) => null;

  /// The lines in force of the confirmed order made from a quote, as typed and as frozen; null without one.
  ({List<StandaloneLine> lines, List<Map<String, Object?>> frozen})? Function(String workspaceId, String quoteId)
  inForceOfQuote = (_, _) => null;

  /// The goods, the service or the order of the linked business that stands from a quote, as the refusal that names it; unset
  /// (the widget tests), nothing does.
  Future<QuoteRefusal?> Function(String workspaceId, String quoteId) keptElsewhere = (_, _) async => null;

  /// What the deposit that stands on [quoteId] says, from the space's money; null without one.
  Map<String, Object?>? depositOf(String? quoteId) => switch (invoicing) {
    final DemoStandaloneInvoiceCommands commands => commands.deposits.say(quoteId),
    _ => null,
  };

  /// What the space's quotes start with that takes a moment (a deposit invoice issued and paid); unset, nothing.
  Future<void> Function()? onFirstRead;
  Future<void>? _starting;
  bool _started = false;

  /// Waits until what the quotes start with is there. It runs once, at the first read; reads that come meanwhile wait for
  /// the same start. Afterwards nothing is waited for: a store shared by several widget tests outlives the clock of the
  /// test that started it, and a future kept from there would never answer the next one.
  Future<void> started() async {
    if (_started) return;
    await (_starting ??= onFirstRead?.call() ?? Future.value());
    _started = true;
    _starting = null;
  }

  /// Whether the quote has an order that stands: it is invoiced from its order, never beside it (1120).
  bool hasOrder(String workspaceId, String quoteId) =>
      (orderOf(workspaceId, quoteId)?.status ?? 'cancelled') != 'cancelled';

  /// The quotes of [workspaceId], in the order they were made.
  DemoTable<DemoQuote> of(String workspaceId) => _byWorkspace.putIfAbsent(
    workspaceId,
    () => DemoTable<DemoQuote>((q) => q.id),
  );

  /// Records [call], raises the failure set for it, and refuses a write the person may not make.
  void check(String call, {bool write = false}) {
    calls.add(call);
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      Error.throwWithStackTrace(failure, StackTrace.current);
    }
    if (write && !mayIssue()) {
      throw const QuoteRefusal(QuoteRefusalKind.notAllowed);
    }
  }

  DemoQuote find(String workspaceId, String id) =>
      of(workspaceId).byId(id) ??
      (throw const QuoteRefusal(QuoteRefusalKind.state));

  /// A new quote for [subjectId], not yet kept, with its number (#4996: taken when it is created).
  DemoQuote newQuote(String subjectId) =>
      DemoQuote('quote-${_next++}', subjectId)..reference = newReference();

  String newReference() => drawNumber?.call('quote') ?? 'QUO-${(_reference++).toString().padLeft(4, '0')}';

  /// The Demo's next invoice number, for a conversion without real invoicing.
  String newInvoiceNumber() => 'INV-${(_invoice++).toString().padLeft(4, '0')}';

  List<StandaloneLine> withIds(List<StandaloneLine> lines) => [
    for (final l in lines)
      if (l.lineId == null) l.withLineId('line-${_line++}') else l,
  ];

  /// Freezes the revision of [q] as the issuer does: each line at the Demo seller's one rate (demoFrozenLine) unless
  /// the buyer's category decides it (#4855), the total the sum of the lines.
  void freeze(String workspaceId, DemoQuote q, DemoQuoteRevision rev) {
    final goods = abroad?.answer(workspaceId, goodsOf(q, rev));
    String before(StandaloneLine l) => vatCategoryOf(workspaceId, q.subjectId, l.supply);
    rev
      ..sent = true
      ..frozen = [
        for (final l in rev.lines)
          demoFrozenLine(
            l,
            vatPercent: vatPercent,
            currency: currency,
            // goods sent abroad count without VAT where every fact is there; a quote that lacks one is not sent
            category: DemoGoodsAbroad.categoryOf(goods, l, rev.lines, before(l)) ?? '',
          ),
      ];
    rev.totalCents = demoFrozenTotal(rev.frozen);
  }

  CustomerQuote view(String workspaceId, DemoQuote q) => demoQuoteView(
    q,
    today: now(),
    currency: currency,
    order: orderOf(workspaceId, q.id),
    deposit: depositOf(q.id),
    abroad: (r) => abroad?.answer(workspaceId, goodsOf(q, r)),
  );
}
