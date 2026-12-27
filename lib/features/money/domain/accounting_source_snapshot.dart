// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/data/read_provenance.dart';
import '../../../core/time/business_day.dart';
import 'invoice_match_row.dart';
import 'purchase_withdrawal.dart';

/// Why a fiscal source was not accepted. None of them is a smaller file:
/// the export stops and says which.
enum AccountingSourceFailure {
  /// The scope is over the producer's row budget; the period must narrow.
  overBudget,

  /// The answer is for another workspace, period, principal or version
  /// than the one asked, or its control totals disagree with its rows.
  inconsistent,

  /// The books changed between the invoice list the person looked at and
  /// the source read: a new invoice, or one whose value moved.
  invoicesMoved,
}

class AccountingSourceException implements Exception {
  const AccountingSourceException(this.failure, this.detail);

  final AccountingSourceFailure failure;
  final String detail;

  @override
  String toString() => 'AccountingSourceException(${failure.name}): $detail';
}

/// The identity and value of one invoice as the source holds it.
typedef SourceInvoice = ({String id, String number, int totalCents});

/// #2587 — one line of an approved purchase document, as the source
/// delivered it: its gross always, its net and tax when it was split.
typedef SourcePurchaseLine = ({
  int lineNo,
  int grossCents,
  int? netCents,
  int? taxCents,
  String recognitionKind,
});

/// #2587 — an approved purchase document of the period (a supplier bill, a
/// credit note or a member's receipt), read in the same snapshot as the
/// sales side, with its lines. [withdrawal] is set on a bill that gave way to
/// the supplier's invoice and on the document that withdraws it.
typedef SourcePurchase = ({
  String id,
  String kind,
  String currency,
  DateTime? dated,
  PurchaseWithdrawal? withdrawal,
  List<SourcePurchaseLine> lines,
});

/// #2564 — the revision of each reference family a period's export depends
/// on, named by the producer in the SAME statement as the rows (0558): the
/// settings, the tax reference, the book profiles and the calendar. Each is
/// an opaque server token that names data, not rows: equal data gives an
/// equal token. An export states them so a reader knows which version of
/// each it was made with.
typedef AccountingSourceRevisions = ({
  String settings,
  String taxReference,
  String bookProfile,
  String calendar,
});

/// The demo's books live in memory: no server versions them.
const AccountingSourceRevisions _demoAccountingSourceRevisions = (
  settings: 'in-memory',
  taxReference: 'in-memory',
  bookProfile: 'in-memory',
  calendar: 'in-memory',
);

/// One book profile of the answer. #3913 — a profile this build cannot read
/// decides the books: the export stops rather than guess its authority or
/// basis; a profile of another workspace stops it too.
BookProfile _profileOf(
  JsonReader p,
  String workspaceId,
  Never Function(String why) bad,
) {
  final profile =
      BookProfile.fromJson(p.json) ?? bad('a book profile this version cannot read');
  if (profile.workspaceId != workspaceId) bad('a profile of another workspace');
  return profile;
}

/// The books of one workspace and period as ONE server response under ONE
/// statement snapshot (`accounting_source_snapshot_v1`, #2365): the ledger
/// and repartitions an export is built from, the invoice headers they sit
/// beside, and the control totals the server computed from those very rows.
/// [fromRpc] accepts it only when it is the answer to the question asked and
/// its own totals agree with its own rows.
class AccountingSourceSnapshot {
  const AccountingSourceSnapshot._({
    required this.provenance,
    required this.invoices,
    required this.ledger,
    required this.repartitions,
    required this.bookProfiles,
    required this.matchedCents,
    required this.matches,
    required this.instalments,
    required this.purchases,
    required this.revisions,
  });

  /// The in-memory demo workspace has no server to snapshot: its books are
  /// read in one call from the same memory, and say so.
  AccountingSourceSnapshot.demo({
    required this.invoices,
    required this.ledger,
    required this.repartitions,
    this.bookProfiles = const [],
    this.purchases = const [],
    this.matches = const {},
    this.instalments = const {},
    this.revisions = _demoAccountingSourceRevisions,
  })  : provenance = const ReadProvenance.traversal(
          reason: 'in-memory demo books',
        ),
        matchedCents = matches.values.fold(0, (a, m) => a + m.paidCents);

  final ReadProvenance provenance;

  /// The settings, tax-reference, book-profile and calendar revisions the
  /// books were read with, from the same statement (#2564).
  final AccountingSourceRevisions revisions;
  final List<SourceInvoice> invoices;
  final List<LedgerEntry> ledger;
  final List<ExpenseRepartition> repartitions;

  /// Every version of every issuer's book profile, read in the same
  /// statement as the books above: the fiscal-year start, functional
  /// currency and basis an export header states are the ones of THIS
  /// snapshot, never of a later, separate read.
  final List<BookProfile> bookProfiles;

  /// Sum of the matches of the in-scope invoices, as delivered.
  final int matchedCents;

  /// The payment matches of the in-scope invoices and of the settlements
  /// that regroup them, by invoice, read in the same statement as the
  /// invoices: an export pairs each document with its payment state of this
  /// snapshot, never with a list loaded earlier.
  final Map<String, InvoiceMatch> matches;

  /// The instalments recorded against the in-scope invoices (#2355), by
  /// invoice, from the same statement (#2365): the tax points of an export
  /// come from here, not from a second read.
  final Map<String, List<TaxPointPayment>> instalments;

  /// The approved purchase documents of the period with their lines (#2587).
  final List<SourcePurchase> purchases;

  /// Parses the answer to a request for [workspaceId] and `[from, to]`
  /// made by [principal]; the instalments' tax points are dated on the calendar of the business
  /// ([timezone], its IANA zone). Strict: an unknown ledger kind or category, a
  /// wrong echo or a total that does not equal the sum of its rows is an
  /// [AccountingSourceException], never a skipped row.
  factory AccountingSourceSnapshot.fromRpc(
    Object? raw, {
    required String workspaceId,
    required String from,
    required String to,
    required String principal,
    String? timezone,
  }) {
    final r = JsonReader.of(raw, context: 'accounting_source_snapshot_v1');
    Never bad(String why) =>
        throw AccountingSourceException(AccountingSourceFailure.inconsistent, why);

    if (r.integer('version') != 1) bad('unsupported version');
    final status = r.string('status');
    if (status == 'refused') {
      throw AccountingSourceException(
        AccountingSourceFailure.overBudget,
        '${r.stringOr('reason')}: ${r.stringOr('action')}',
      );
    }
    if (status != 'ok') bad('unknown status $status');
    if (r.string('workspace_id') != workspaceId) bad('another workspace');
    if (r.string('from') != from || r.string('to') != to) bad('another period');
    if (r.string('principal') != principal) bad('another principal');
    final cutoff = r.string('cutoff');
    if (cutoff.isEmpty) bad('no snapshot named');
    final revisions = _revisions(r, bad);

    final invoices = r.objects(
      'invoices',
      (i) => (
        id: i.string('id'),
        number: i.string('number'),
        totalCents: i.integer('total_cents'),
      ),
    );
    final ledger = r.objects('ledger', _strictLedger);
    final repartitions = r.objects(
      'repartitions',
      (row) => ExpenseRepartition.fromJson(row.json),
    );
    final matchRows = r.objects('matches', invoiceMatchOf);
    final matched = [for (final m in matchRows) m.paidCents];
    // An answer without the profiles is an older producer: the export
    // stops, it does not assume "no profile".
    if (r.raw('book_profiles') is! List) bad('no book profiles in the answer');
    final profiles = r.objects(
      'book_profiles',
      (p) => _profileOf(p, workspaceId, bad),
    );

    // An answer without the purchases is an older producer: stop, never
    // read it as "nothing was bought".
    if (r.raw('purchases') is! List) bad('no purchases in the answer');
    final purchases = r.objects('purchases', _purchase);

    final totals = r.objectOrAbsent('totals');
    final instalmentRows = _instalments(r, totals, bad, timezone);
    void agree(String what, JsonReader t, int count, int value, String key) {
      if (t.integer('count') != count || t.integer(key) != value) {
        bad('$what totals disagree with the rows');
      }
    }

    int sum(Iterable<int> xs) => xs.fold(0, (a, b) => a + b);
    agree('invoice', totals.objectOrAbsent('invoices'), invoices.length,
        sum(invoices.map((i) => i.totalCents)), 'total_cents');
    agree('match', totals.objectOrAbsent('matches'), matched.length,
        sum(matched), 'paid_cents');
    agree('ledger', totals.objectOrAbsent('ledger'), ledger.length,
        sum(ledger.map((e) => e.amountCents)), 'sum_cents');
    final l = totals.objectOrAbsent('ledger');
    if (l.integer('credit_cents') !=
            sum(ledger
                .where((e) => e.kind == LedgerKind.credit)
                .map((e) => e.amountCents)) ||
        l.integer('charge_cents') !=
            sum(ledger
                .where((e) => e.kind == LedgerKind.charge)
                .map((e) => e.amountCents))) {
      bad('ledger sides disagree with the rows');
    }
    agree('repartition', totals.objectOrAbsent('repartitions'),
        repartitions.length, sum(repartitions.map((x) => x.amountCents)),
        'amount_cents');
    final lines = [for (final p in purchases) ...p.lines];
    final pu = totals.objectOrAbsent('purchases');
    if (pu.integer('count') != purchases.length ||
        pu.integer('line_count') != lines.length ||
        pu.integer('gross_cents') != sum(lines.map((l) => l.grossCents))) {
      bad('purchase totals disagree with the rows');
    }
    final pt = totals.objectOrAbsent('book_profiles');
    if (pt.integer('count') != profiles.length ||
        pt.integer('revision_sum') != sum(profiles.map((p) => p.revision))) {
      bad('book profile totals disagree with the rows');
    }

    return AccountingSourceSnapshot._(
      provenance: ReadProvenance.snapshot(
        sourceRevision: cutoff,
        target: workspaceId,
        principal: principal,
        queryFingerprint: 'accounting_source_snapshot_v1/$from/$to',
      ),
      invoices: invoices,
      ledger: ledger,
      repartitions: repartitions,
      bookProfiles: profiles,
      matchedCents: sum(matched),
      matches: matchesWithRefunds({for (final m in matchRows) m.invoiceId: m}, _refunds(r, timezone)),
      instalments: instalmentsByInvoice(instalmentRows),
      purchases: purchases,
      revisions: revisions,
    );
  }

  /// Refuses unless every invoice of the source is one the person already
  /// holds, with the same value: an invoice issued or changed since the list
  /// was loaded means the export would mix two moments.
  void requireInvoicesHeld(Iterable<SourceInvoice> held) {
    final byId = {for (final i in held) i.id: i};
    for (final i in invoices) {
      final h = byId[i.id];
      if (h == null || h.totalCents != i.totalCents) {
        throw AccountingSourceException(
          AccountingSourceFailure.invoicesMoved,
          'invoice ${i.number} is not as loaded',
        );
      }
    }
  }
}

/// An answer without the four revisions is an older producer: the export
/// could not state which settings, tax reference, book profile and calendar
/// it was made with, so it stops (#2564). Each token must be named, as text.
AccountingSourceRevisions _revisions(JsonReader r, Never Function(String) bad) {
  if (r.raw('revisions') is! Map) bad('no revisions in the answer');
  final named = r.objectOrAbsent('revisions');
  String token(String key) {
    final value = named.raw(key);
    if (value is! String || value.isEmpty) bad('no $key revision in the answer');
    return value;
  }

  return (
    settings: token('settings'),
    taxReference: token('tax_reference'),
    bookProfile: token('book_profile'),
    calendar: token('calendar'),
  );
}

/// #2365 — the instalments of the in-scope invoices, agreeing with their
/// totals. An answer without them is an older producer: the export stops,
/// it never reads that as "nothing was paid in parts".
List<({String invoiceId, TaxPointPayment payment})> _instalments(
  JsonReader r,
  JsonReader totals,
  Never Function(String) bad,
  String? timezone,
) {
  if (r.raw('instalments') is! List) bad('no instalments in the answer');
  final rows = r.objects('instalments', (row) => invoiceInstalmentOf(row, timezone: timezone));
  final t = totals.objectOrAbsent('instalments');
  if (t.integer('count') != rows.length ||
      t.integer('amount_cents') !=
          rows.fold<int>(0, (a, i) => a + i.payment.cents)) {
    bad('instalment totals disagree with the rows');
  }
  return rows;
}

/// The parts in which the credit notes of the period were paid back. A part whose way was asked, or one of several, was
/// given a day: it is read on the calendar of the business ([timezone]), as an instalment is. A single part without a
/// way keeps the instant of its match. An answer without them knows each payout as one amount, on its match.
Map<String, List<CreditNoteRefund>> _refunds(JsonReader r, String? timezone) {
  if (r.raw('credit_note_refunds') is! List) return const {};
  final byNote = creditNoteRefundsByNote(r.objects('credit_note_refunds', creditNoteRefundOf));
  return {
    for (final MapEntry(key: id, value: parts) in byNote.entries)
      id: parts.length == 1 && parts.single.way == null
          ? parts
          : [for (final p in parts) p.copyOn(businessDateOf(p.paidAt, timezone))],
  };
}

SourcePurchase _purchase(JsonReader row) {
  // The day the ledger books it; a server that does not say it yet gives the two dates it is read from.
  final dated = row.stringOrNull('booked_on') ?? row.stringOrNull('original_date') ?? row.stringOrNull('received_on');
  return (
    id: row.string('id'),
    kind: row.string('kind'),
    currency: row.string('currency'),
    dated: dated == null ? null : DateTime.parse(dated),
    withdrawal: PurchaseWithdrawal.ofDocument(row),
    lines: row.objects(
      'lines',
      (l) => (
        lineNo: l.integer('line_no'),
        grossCents: l.integer('gross_cents'),
        netCents: l.intOrNull('net_cents'),
        taxCents: l.intOrNull('tax_cents'),
        recognitionKind: l.string('recognition_kind'),
      ),
    ),
  );
}

LedgerEntry _strictLedger(JsonReader row) {
  final kind = LedgerKind.values.asNameMap()[row.string('kind')];
  final category = LedgerCategory.values.asNameMap()[row.string('category')];
  if (kind == null || category == null) {
    throw AccountingSourceException(
      AccountingSourceFailure.inconsistent,
      'unknown ledger kind/category ${row.string('kind')}/${row.string('category')}',
    );
  }
  return LedgerEntry(
    system: SystemColumns.fromRow(row.json),
    id: row.string('id'),
    memberId: row.string('member_id'),
    kind: kind,
    category: category,
    amountCents: row.integer('amount_cents'),
    description: row.stringOr('description'),
    period: row.stringOr('period'),
    createdAt: row.dateTime('created_at'),
    occurredOn: row.dateTimeOrNull('occurred_on'),
  );
}
