// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2365 — the posting rules: how the documents of a period become entries of
// the books, resolved on the issuer's chart. One unit, pure, the reference
// the server engine (`compute_postings`) is held to.
//
//   * invoice: Dr customers the gross; Cr `revenue:<group>` the net and Cr
//     `vat_output:<group>` the tax, per rate group. The goods of the group
//     and their tax follow on `revenue_goods:<group>` where the book has an
//     account for them; without one they stay in the revenue. A credit note is the
//     same entry mirrored. A payment netted on it (#2542) is its own entry
//     on the invoice day, Dr bank / Cr customers. A netted expense credit
//     books nothing (0524): the member's receipt booked the expense against
//     the member's account (posting_rules_purchases.dart).
//     A voided invoice and a settlement book nothing:
//     the settlement's payment is allocated to its sources
//     ([accountingView]).
//   * receipt (a confirmed match): Dr bank / Cr customers on the match day;
//     a negative match is a refund and mirrors it, and so is a refunded
//     credit note, whose match holds the amount paid out (0436).
//   * write-off (`writeoffAt`): Dr `write_off` the net and Dr
//     `vat_output:<group>` the tax regularised of the open rest, split over
//     the rate groups by their gross; Cr customers that rest.
//   * tax point (0521): an invoice whose output tax is not exactly due on
//     its issue day credits it to `vat_pending`; each tax point releases
//     its share (posting_tax_points.dart), Dr `vat_pending` / Cr `vat_output:<group>`.
//
// A qualified role resolves first and falls back to its base; a base with
// no mapping blocks with the role named. Nothing is guessed.

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/trace/trace_logger.dart';
import 'accounting_view.dart';
import 'posting_book.dart';
import 'posting_tax_points.dart';

export 'posting_book.dart';

/// The postings of [invoices] and their [matches], on [book]. [groupOf]
/// names the rate group of a VAT total (the tax reference's `rate` rows).
/// With [taxPoints], the parts of `vatTaxPointParts`, tax not due on the issue
/// day waits on `vat_pending`, that of goods and that of services on its own.
PostingSet postingsOf({
  required List<Invoice> invoices,
  required Map<String, InvoiceMatch> matches,
  required PostingBook book,
  required String Function(InvoiceVatTotal total) groupOf,
  VatTaxPointIndex? taxPoints,
}) {
  final view = accountingView(invoices, matches);
  final postings = <Posting>[];
  for (final invoice in view.invoices) {
    if (invoice.isVoided) continue;
    try {
      exponentOf(invoice.currency);
    } on AccountingException catch (e, st) {
      TraceLogger.instance.log(TraceLevel.debug, 'money', 'posting_rules: AccountingException handled', error: e, stackTrace: st);
      book.block(PostingBlock.unsupportedCurrency, invoice.currency);
      continue;
    }
    final waiting = waitingTaxOf(invoice, taxPoints);
    postings.addAll([
      ..._document(invoice, book, groupOf, waiting: waiting),
      ..._settled(
        invoice,
        view.matches[invoice.id],
        book,
        groupOf,
        waiting: waiting,
        taxPoints: taxPoints,
      ),
      if (waiting.goods || waiting.rest)
        ...releasedTax(invoice, view.matches[invoice.id], taxPoints!, book, groupOf, waiting: waiting),
    ]);
  }
  postings.sort(comparePostings);
  return PostingSet(postings, book.blockers);
}

/// The books' order: by date, then journal, then document number.
int comparePostings(Posting a, Posting b) {
  final byDate = a.date.compareTo(b.date);
  if (byDate != 0) return byDate;
  final byJournal = a.journal.index.compareTo(b.journal.index);
  if (byJournal != 0) return byJournal;
  return a.documentNumber.compareTo(b.documentNumber);
}

/// The untaxed credits netted on [i] (#2542): a payment the member made
/// and an expense advanced for the space, both reducing what is owed.
Iterable<InvoiceLine> _netted(Invoice i, String kind) => i.lines.where(
  (l) => l.kind == kind && l.vatPercent == 0 && l.amountCents < 0,
);

/// The taxed gross of [parts]: what a sales entry debits the customer.
int _gross(List<SalePart> parts) => parts.fold<int>(0, (s, p) => s + p.gross);

List<Posting> _document(
  Invoice i,
  PostingBook book,
  String Function(InvoiceVatTotal) groupOf, {
  required TaxWaiting waiting,
}) {
  final day = i.issuedAt;
  final parts = salePartsOf(i, groupOf);
  final gross = _gross(parts);
  final paid = _netted(i, 'payment').fold<int>(0, (s, l) => s - l.amountCents);
  final spent = _netted(i, 'expense').fold<int>(0, (s, l) => s - l.amountCents);
  if (gross - paid - spent != i.totalCents) {
    book.block(PostingBlock.unbalanced, i.number);
    return const [];
  }
  Posting netted(
    PostingJournal journal,
    PostingKind kind,
    BookRole role,
    int cents,
  ) => Posting(
    journal: journal,
    date: day,
    kind: kind,
    documentId: i.id,
    documentNumber: i.number,
    lines: [
      ?postingLine(role, book.code(role, day), amountIn(i, cents), debitSide: true),
      ?postingLine(
        BookRole.customers,
        book.code(BookRole.customers, day),
        amountIn(i, cents),
        debitSide: false,
      ),
    ],
  );
  final lines = <PostingLine>[
    ?postingLine(
      BookRole.customers,
      book.code(BookRole.customers, day),
      amountIn(i, gross),
      debitSide: true,
    ),
    for (final p in parts) ...saleLines(i, p, book, day, waiting: waiting),
  ];
  return [
    Posting(
      journal: PostingJournal.sales,
      date: day,
      kind: i.isCreditNote ? PostingKind.creditNote : PostingKind.invoice,
      documentId: i.id,
      documentNumber: i.number,
      lines: lines,
    ),
    // A netted payment is money in on the bank (#2542); a netted expense
    // only settles the member's account its receipt credited (0524).
    if (paid != 0)
      netted(PostingJournal.bank, PostingKind.receipt, BookRole.bank, paid),
  ];
}

/// The receipt or refund of [m], and the write-off of what it left open.
List<Posting> _settled(
  Invoice i,
  InvoiceMatch? m,
  PostingBook book,
  String Function(InvoiceVatTotal) groupOf, {
  required TaxWaiting waiting,
  VatTaxPointIndex? taxPoints,
}) {
  if (m == null || m.pending) return const [];
  final rest = refundedCents(i, m) > 0 ? 0 : writtenOffCents(i, m);
  return [
    // Money paid back on a credit note leaves the bank: it is signed as such.
    for (final (:cents, :on, :out, :part, :receipt) in moneyMovesOf(i, m))
      if (cents != 0)
      Posting(
        journal: PostingJournal.bank,
        date: on,
        kind: out ? PostingKind.refund : PostingKind.receipt,
        part: part,
        receivedOn: receipt?.receivedOn,
        documentId: i.id,
        documentNumber: i.number,
        lines: [
          ?postingLine(
            BookRole.bank,
            book.code(BookRole.bank, on),
            amountIn(i, out ? -cents : cents),
            debitSide: true,
          ),
          ?postingLine(
            BookRole.customers,
            book.code(BookRole.customers, on),
            amountIn(i, out ? -cents : cents),
            debitSide: false,
          ),
        ],
      ),
    if (m.writeoffAt case final day? when rest > 0)
      _writeOff(
        i,
        rest,
        day,
        book,
        groupOf,
        waiting: waiting,
        taxPoints: taxPoints,
      ),
  ];
}

/// [rest] of [i] written off on [day]: split over the rate groups by their
/// gross (the last group takes the rounding), each part into net and tax by
/// its own ratio. The tax that still waits ([stillWaiting]) is cleared from
/// `vat_pending`, which it never left (0526), the other from `vat_output`.
Posting _writeOff(
  Invoice i,
  int rest,
  DateTime day,
  PostingBook book,
  String Function(InvoiceVatTotal) groupOf, {
  required TaxWaiting waiting,
  VatTaxPointIndex? taxPoints,
}) {
  final parts = salePartsOf(i, groupOf);
  final gross = _gross(parts);
  final lines = <PostingLine>[];
  var left = rest;
  for (var k = 0; k < parts.length; k++) {
    final t = parts[k];
    final part = k == parts.length - 1 || gross == 0
        ? left
        : rest * t.gross ~/ gross;
    left -= part;
    final tax = t.gross == 0 ? 0 : part * t.vat ~/ t.gross;
    final waits = stillWaiting(i, t, tax, waiting, taxPoints);
    lines.addAll([
      ?postingLine(
        BookRole.writeOff,
        book.code(BookRole.writeOff, day),
        amountIn(i, part - tax),
        debitSide: true,
      ),
      ?postingLine(
        BookRole.vatPending,
        waits == 0 ? null : book.code(BookRole.vatPending, day),
        amountIn(i, waits),
        debitSide: true,
      ),
      ?postingLine(
        BookRole.vatOutput,
        waits != 0 && tax == waits ? null : book.code(BookRole.vatOutput, day, qualifier: t.group),
        amountIn(i, tax - waits),
        debitSide: true,
        qualifier: t.group,
      ),
    ]);
  }
  final customers = postingLine(
    BookRole.customers,
    book.code(BookRole.customers, day),
    amountIn(i, rest),
    debitSide: false,
  );
  if (customers != null) lines.add(customers);
  return Posting(
    journal: PostingJournal.other,
    date: day,
    kind: PostingKind.writeOff,
    documentId: i.id,
    documentNumber: i.number,
    lines: lines,
  );
}
