// SPDX-License-Identifier: AGPL-3.0-or-later
/// The **audit trail** (#669): every money event of the period, in the
/// order it happened, with who did it.
///
/// CALLED A TRAIL, NEVER AN "AUDIT FILE", and the distinction is the
/// whole reason this file can exist. A national audit file — SAF-T(PT)
/// accounting, FAIA, JPK_KR, D406 — is a regulated artefact with a
/// published schema, a validator and a conformance claim. This is not
/// one and does not pretend to be. It is the evidence *behind* the
/// numbers: the thing an accountant or an inspector actually asks for
/// first, before any schema comes up.
///
/// WHAT MAKES IT A TRAIL RATHER THAN A REPORT. Three properties, and
/// losing any one of them makes it worthless for the job:
///
///  1. **Nothing is filtered.** Voided invoices, pending settlements,
///     write-offs and credit notes are all here. An export that showed
///     only the tidy rows would answer "what do you say happened",
///     which is the one question an audit is not asking.
///  2. **Every row names its actor.** "Who voided this invoice" is the
///     first question about a voided invoice, and a trail that cannot
///     answer it sends someone into the database by hand.
///  3. **Reversals sit next to what they reverse.** A credit note whose
///     `relates_to` is empty is just another document; with it, the
///     pair reads as one correction.
///
/// One flat CSV rather than a bundle of files: it gets opened in a
/// spreadsheet, sorted by date, and read. A zip of six sheets is worse
/// at exactly that.
library;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/i18n/money_format.dart';
import '../../../core/text/csv.dart';
import '../../../core/time/business_day.dart';
import 'accounting_source_snapshot.dart';
import 'till_second_person.dart';

/// The export log's format id of the fiscal-year archive.
const String _archiveFormatId = 'bundle';

/// One row of the trail, already flattened. Keeping this as an explicit
/// type rather than a tuple is what lets the sort below be about the
/// EVENT time — an invoice's issue date and a payment's booking date are
/// different fields on different objects, and mixing them up puts a
/// settlement before the invoice it settles.
class AuditEvent {
  const AuditEvent({
    required this.at,
    required this.kind,
    required this.reference,
    required this.description,
    required this.amountCents,
    this.actor = '',
    this.counterparty = '',
    this.relatesTo = '',
    this.status = '',
  });

  /// When the event HAPPENED, not when it was recorded. A payment
  /// booked on the day the money moved (0070) belongs on that day, or
  /// the trail disagrees with the bank statement beside it. On the
  /// clock of the business: its year, month, day and hour are the ones
  /// it had there, and a day without an hour is the first moment of it.
  final DateTime at;

  /// [at] as the clock of the business showed it (ISO 8601), the one form
  /// every event of a file is written in.
  String get time {
    final shown = DateTime.utc(at.year, at.month, at.day, at.hour, at.minute, at.second, at.millisecond, at.microsecond);
    return shown.toIso8601String().replaceFirst('Z', '');
  }

  /// 'invoice', 'void', 'payment', 'credit', 'writeoff'; #2377 'export'
  /// and 'archive' for a file handed out; 'decided_alone' for a refund or a cash difference at the till that nobody else
  /// could approve.
  final String kind;

  /// The document number — how a row ties back to something physical.
  final String reference;
  final String description;

  /// Signed. A credit and a write-off REDUCE what is owed, and showing
  /// them positive would let a column sum look like revenue.
  final int amountCents;

  /// Who did it. Empty when the system did it on its own, which is
  /// itself an answer.
  final String actor;
  final String counterparty;

  /// The document this one corrects, if any.
  final String relatesTo;
  final String status;
}

const _columns = [
  'happened_on',
  'kind',
  'reference',
  'relates_to',
  'description',
  'amount',
  'counterparty',
  'actor',
  'status',
];

/// The payment events of [invoice]: one for its [match], or one per part of a credit note that was paid back in parts
/// or kept as credit.
///
/// Pending settlements are IN the trail — see the header. A mapped journal
/// must exclude them; a trail that hid them would show an invoice as unpaid
/// while someone is mid-validation.
///
/// The match has the moment it was made; a part has the calendar day it was given back on.
List<AuditEvent> _paymentEvents(Invoice invoice, InvoiceMatch match, String? timezone) {
  final text = match.note.isEmpty ? 'Payment' : match.note;
  AuditEvent event(DateTime at, int cents, String description) => AuditEvent(
    at: at,
    kind: 'payment',
    reference: invoice.number,
    relatesTo: invoice.number,
    description: description,
    amountCents: cents,
    actor: match.byName,
    counterparty: invoice.memberName,
    status: match.status,
  );
  final parts = match.refunds;
  if (parts.length < 2 && !parts.any((r) => r.keptAsCredit)) {
    return [event(onBusinessClock(match.matchedAt, timezone), match.paidCents, text)];
  }
  return [
    for (final r in parts)
      event(startOfBusinessDay(r.paidAt, timezone), r.amountCents, r.keptAsCredit ? 'Kept as credit' : text),
  ];
}

/// #2377 — every file handed out is an access to the books (GeBüV art. 8):
/// who made it, when, which format and its digest. The archive is its own
/// kind, so a download of the whole year reads apart from one file.
AuditEvent _exportEvent(BookExport e, Map<String, String> memberNames, String? timezone) => AuditEvent(
  at: onBusinessClock(e.exportedAt, timezone),
  kind: e.formatId == _archiveFormatId ? 'archive' : 'export',
  reference: e.formatId,
  description: 'sha256 ${e.sha256}',
  amountCents: 0,
  actor: memberNames[e.exportedByMemberId] ?? e.exportedByMemberId ?? '',
  status: e.closedPeriod ? 'closed' : 'open',
);

/// One movement of a member's account.
AuditEvent _ledgerEvent(LedgerEntry entry, String? timezone) => AuditEvent(
  // `occurredOn` is what HAPPENED (0070): a transfer made on the 3rd and
  // recorded on the 26th belongs on the 3rd, or the trail disagrees
  // with the bank statement it will be read beside.
  at: switch (entry.occurredOn) {
    final day? => startOfBusinessDay(day, timezone),
    null => onBusinessClock(entry.createdAt, timezone),
  },
  kind: entry.category.name,
  reference: entry.id,
  description: entry.description,
  // The sign already carries the direction: a credit reduces what
  // is owed. Re-deriving it from `kind` here would be a second
  // opinion about something the ledger already decided.
  amountCents: entry.amountCents,
  counterparty: entry.memberId,
  status: entry.kind.name,
);

/// A refund or a cash difference at the till that the only holder of the right decided alone: who, how much and above
/// which limit. Money given back is negative; a difference keeps its sign.
AuditEvent _decidedAloneEvent(TillDecidedAlone d, Map<String, String> memberNames, String? timezone) {
  final refund = d.action == TillSecondPersonAction.refund;
  final limit = d.limitMinor;
  return AuditEvent(
    at: onBusinessClock(d.at, timezone),
    kind: 'decided_alone',
    reference: d.reference,
    relatesTo: d.reference,
    description: '${refund ? 'Till refund' : 'Cash difference'} without a second person'
        '${limit == null ? '' : ', limit ${minorToText(limit, d.currency)}'}',
    amountCents: refund ? -d.amountMinor : d.amountMinor,
    actor: memberNames[d.memberId] ?? d.memberId,
    status: 'applied',
  );
}

/// What a member did beside the documents: the files handed out, what was
/// decided alone at the till, and the names of those who did it.
typedef AuditedActs = ({
  List<BookExport> exports,
  List<TillDecidedAlone> decidedAlone,
  Map<String, String> memberNames,
});

/// Flattens invoices, settlements and ledger movements into one ordered
/// trail, on the clock of the business in [timezone]: an invoice carries
/// that clock already, every other moment is put on it.
List<AuditEvent> buildAuditEvents({
  required List<Invoice> invoices,
  required Map<String, InvoiceMatch> matches,
  required String? timezone,
  List<LedgerEntry> ledger = const [],
  AuditedActs acts = (exports: const [], decidedAlone: const [], memberNames: const {}),
}) {
  final events = <AuditEvent>[
    for (final e in acts.exports) _exportEvent(e, acts.memberNames, timezone),
    for (final d in acts.decidedAlone) _decidedAloneEvent(d, acts.memberNames, timezone),
  ];

  for (final invoice in invoices) {
    // #2365 — a credit note charges nothing (`chargesCents` is the
    // positive positions): its value is its signed total, or the trail
    // shows a correction of zero.
    final worth = invoice.isCreditNote ? invoice.totalCents : invoice.chargesCents;
    events.add(AuditEvent(
      at: invoice.issuedAt,
      kind: 'invoice',
      reference: invoice.number,
      relatesTo: invoice.replacesNumber,
      description: invoice.title,
      amountCents: worth,
      actor: invoice.issuerName,
      counterparty: invoice.memberName,
      status: invoice.isVoided ? 'voided' : 'issued',
    ));

    // The void is its OWN event, on its own date. Folding it into the
    // invoice row would put a cancellation on the issue date and lose
    // the gap between the two, which is the interesting part.
    if (invoice.voidedAt case final voidedAt?) {
      events.add(AuditEvent(
        at: voidedAt,
        kind: 'void',
        reference: invoice.number,
        relatesTo: invoice.number,
        description: 'Voided',
        // Negative: it takes back exactly what the invoice charged.
        amountCents: -worth,
        actor: invoice.voidedByName,
        counterparty: invoice.memberName,
        status: 'voided',
      ));
    }

    if (matches[invoice.id] case final match?) {
      events.addAll(_paymentEvents(invoice, match, timezone));
      // #2365 — the write-off is its own event, on its own date: what was
      // still owed when the owner gave it up. Negative, like a credit.
      if (match.writeoffAt case final writtenOffAt?) {
        final owed = writtenOffCents(invoice, match);
        events.add(AuditEvent(
          at: onBusinessClock(writtenOffAt, timezone),
          kind: 'writeoff',
          reference: invoice.number,
          relatesTo: invoice.number,
          description: 'Written off',
          amountCents: owed > 0 ? -owed : 0,
          actor: match.byName,
          counterparty: invoice.memberName,
          status: match.status,
        ));
      }
    }
  }

  // Chronological. A trail out of order is a list.
  return events
    ..addAll(ledger.map((e) => _ledgerEvent(e, timezone)))
    ..sort((a, b) => a.at.compareTo(b.at));
}

/// [currencyCode] — the workspace's currency, which sets the amounts' digits.
/// [source] — the revisions of the settings, tax reference, book profile and
/// calendar the one fiscal source was read with (#2564): when given, the
/// trail states which version of each it was made with.
String buildAuditTrailCsv({
  required List<AuditEvent> events,
  required DateTime generatedAt,
  required String workspaceName,
  AccountingSourceRevisions? source,
  String? currencyCode,
}) {

  final buffer = StringBuffer()
    ..writeln('# DesKilo audit trail — $workspaceName')
    ..writeln('# generated ${generatedAt.toIso8601String()}')
    ..writeln('# ${events.length} event(s), oldest first');
  if (source != null) {
    buffer.writeln('# made with: settings ${source.settings}; '
        'tax reference ${source.taxReference}; '
        'book profile ${source.bookProfile}; calendar ${source.calendar}');
  }
  buffer
    // The disclaimer is not boilerplate: someone will be handed this
    // file in an audit, and they must not present it as a national
    // audit file.
    ..writeln('# This is the evidence behind the numbers, not a '
        'regulated audit file. Nothing is filtered: voided documents, '
        'pending settlements and reversals are all included.')
    ..writeln(_columns.join(','));

  for (final event in events) {
    buffer.writeln([
      isoDay(event.at),
      event.kind,
      // #2385 — the shared cell writer: quotes doubled, line breaks and
      // other control characters a space, formula starts defused.
      csvCell(event.reference),
      csvCell(event.relatesTo),
      csvCell(event.description),
      // The trail has no currency column: the amounts are in the workspace's
      // currency (#2488); a file without it is refused, never guessed (#3658).
      minorToText(event.amountCents, requireCurrency(currencyCode, where: 'audit trail')),
      csvCell(event.counterparty),
      csvCell(event.actor),
      csvCell(event.status),
    ].join(','));
  }
  return buffer.toString();
}
