// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2365 — what the books receive: one posting per document event, each one
// journal, one date, one document, its lines balanced to the cent. Every
// exporter serialises the same postings (the posting contract of #2365);
// the rules that derive them are `posting_rules.dart`.
//
// Pure Dart; every amount is an [AccountingAmount], never a double.

import 'accounting_amount.dart';
import 'book_role.dart';
import 'json_reader.dart';

enum PostingBlock {
  /// The currency has no reviewed exponent.
  unsupportedCurrency,

  /// A role the posting needs has no mapping for the document's day.
  unmappedRole,

  /// The mapped account is gone, not a posting account, or of a type
  /// that does not fit the role.
  badAccount,

  /// A tax component nobody classified.
  unclassifiedTax,

  /// Amounts in more than one currency met in one document.
  currencyMismatch,

  /// A sum past ±(2^53 − 1) minor units.
  outOfRange,

  /// #2365 — a document whose parts do not add up to its total.
  unbalanced,

  /// A document in another currency than the space's with no exchange
  /// rate recorded for it, named `reference (currency)`.
  missingRate,

  /// Documents no issuer answers for (`documents_without_issuer`): they are
  /// left out of the postings. The subject is the first one's number.
  documentsWithoutIssuer,

  /// #3884 -- entries (or a block) this build does not know: a role, a kind,
  /// a journal or a block a newer server sends. The subject names the
  /// document. The entry is left out of the postings and, because a total
  /// without it would be wrong, every export refuses (a closing is the
  /// server's and reads no client postings).
  unreadable,
}

class PostingBlocker {
  const PostingBlocker(this.block, this.subject, {this.count = 1});
  final PostingBlock block;

  /// The role, currency or tax the block is about.
  final String subject;

  /// How many documents the block is about; the server counts them for
  /// [PostingBlock.documentsWithoutIssuer] only.
  final int count;

  @override
  String toString() => 'PostingBlocker(${block.name}: $subject)';
}

class PostingLine {
  const PostingLine({
    required this.role,
    required this.accountCode,
    required this.debit,
    required this.credit,
    this.qualifier,
    this.original,
  });

  final BookRole role;

  /// The rate group or provider of a qualified role (`revenue:standard`),
  /// null for the base.
  final String? qualifier;
  final String accountCode;

  /// Exactly one of the two is non-zero.
  final AccountingAmount debit;
  final AccountingAmount credit;

  /// The amount in the document's own currency this line was converted
  /// from at the document's recorded rate; null when the document is in
  /// the book's currency.
  final AccountingAmount? original;
}

/// The journal a posting belongs to, with its usual code.
enum PostingJournal {
  sales('VE'),
  bank('BQ'),
  purchases('HA'),
  other('OD');

  const PostingJournal(this.code);
  final String code;
}

/// The event of a document a posting books.
enum PostingKind {
  invoice('invoice'),
  creditNote('credit_note'),
  receipt('receipt'),
  refund('refund'),
  writeOff('write_off'),
  expense('expense'),
  supplierBill('supplier_bill'),
  supplierCreditNote('supplier_credit_note'),

  /// The app withdrew a bill it had written, because the supplier's invoice took its place.
  supplierBillWithdrawn('supplier_bill_withdrawn'),
  supplierPayment('supplier_payment'),

  /// #2365 (0521) — output tax leaving `vat_pending` on its tax point.
  vatRelease('vat_release'),

  /// #2365 (0524) — a member's approved receipt, credited to the member's
  /// account, and the money paid back to them.
  memberReceipt('member_receipt'),
  reimbursement('reimbursement'),

  /// #3152 (0622) — the acquisition tax of a service bought abroad: input
  /// VAT for its deductible share, output VAT for the tax owed.
  acquisitionTax('acquisition_tax'),

  /// A cost and an income booked from a movement of the bank, without a bill
  /// or an invoice.
  bankCost('bank_cost'),
  bankIncome('bank_income'),

  /// The owner's own money, put into the business or taken out of it: the
  /// bank against [BookRole.ownMoney], no income and no cost.
  ownMoneyIn('own_money_in'),
  ownMoneyOut('own_money_out'),

  /// The till: the sales of a closed day, a correction of a sale, the money
  /// given back for one outside a counted drawer, and an invoice paid at the
  /// till whose payment was taken back there, on both of its days.
  tillDay('till_day'),
  tillCorrection('till_correction'),
  tillRefund('till_refund'),
  tillPayment('till_payment'),
  tillPaymentReversed('till_payment_reversed'),

  /// Money brought from the till that arrived at the bank, or its taking-back.
  tillDeposit('till_deposit'),

  /// Card takings of the till the bank paid, or their taking-back; the charge
  /// it kept is a [bankCost] of its own.
  tillCards('till_cards');

  const PostingKind(this.wire);
  final String wire;

  /// Whether the entry books what was sold at the till to customers nobody
  /// names. A payment of an invoice is not one: the invoice has its customer.
  bool get isTillSale => this == tillDay || this == tillCorrection || this == tillRefund;
}

/// The till receipts an entry sums up: the first number, the last one and how
/// many there are.
typedef PostingReceipts = ({String first, String last, int count});

/// One entry of the books.
class Posting {
  const Posting({
    required this.journal,
    required this.date,
    required this.kind,
    required this.documentId,
    required this.documentNumber,
    required this.lines,
    this.valueDate,
    this.bankReference = '',
    this.part = 1,
    this.receivedOn,
    this.receipts,
    this.soldOn,
  });

  final PostingJournal journal;
  final DateTime date;
  final PostingKind kind;
  final String documentId;
  final String documentNumber;
  final List<PostingLine> lines;

  /// #2380 (0635) — the value date of the bank statement line an invoice's
  /// receipt was reconciled with: the day the money moved at the bank, a
  /// fact apart from [date] (the day the entry was booked). Null when no
  /// statement line is linked to the entry.
  final DateTime? valueDate;

  /// The reference the bank gave that line; '' when there is none.
  final String bankReference;

  /// Which part of a credit note's refund, which payment of an invoice, or
  /// which day of a till session over midnight the entry books, counted as
  /// they were recorded; 1 on every other entry.
  final int part;

  /// The day the money came in, told only when it is another one than
  /// [date]: a payment that waited for its approval.
  final DateTime? receivedOn;

  /// The till receipts a day at the till holds; null on every other entry and
  /// on a day that only moved money.
  final PostingReceipts? receipts;

  /// The day of the sale, told only when it is another one than [date]: a sale
  /// that became final after the period of its day was closed.
  final DateTime? soldOn;

  /// Debits equal credits, exactly.
  bool get balanced {
    var debit = 0;
    var credit = 0;
    for (final l in lines) {
      debit += l.debit.minor;
      credit += l.credit.minor;
    }
    return lines.isNotEmpty && debit == credit;
  }
}

/// The postings of a period, or what stops them.
class PostingSet {
  const PostingSet(this.postings, this.blockers);

  /// The server's answer (`compute_postings`, 0518).
  ///
  /// #3884 -- an entry with a role, kind or journal this build does not know
  /// is not guessed and does not fail the answer: it is left out and
  /// replaced by one [PostingBlock.unreadable] blocker naming its document,
  /// so the entries that can be read are returned while every export
  /// refuses. A malformed entry is still a shape error.
  factory PostingSet.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json, context: 'compute_postings');
    final blockers = <PostingBlocker>[];
    final postings = <Posting>[];
    for (final p in r.list('postings')) {
      final read = _postingFromJson(p);
      if (read.posting != null) {
        postings.add(read.posting!);
      } else {
        blockers.add(PostingBlocker(PostingBlock.unreadable, read.document));
      }
    }
    for (final b in r.list('blockers')) {
      blockers.add(_blockerFromJson(JsonReader.of(b, context: 'posting blocker')));
    }
    return PostingSet(postings, blockers);
  }

  final List<Posting> postings;
  final List<PostingBlocker> blockers;

  /// How many entries (or blocks) this build could not read.
  int get unreadable =>
      blockers.where((b) => b.block == PostingBlock.unreadable).length;
}

/// The one block the server names in snake case.
const _documentsWithoutIssuerWire = 'documents_without_issuer';

PostingBlocker _blockerFromJson(JsonReader r) {
  final wire = r.string('block');
  final subject = r.string('subject');
  if (wire == _documentsWithoutIssuerWire) {
    return PostingBlocker(
      PostingBlock.documentsWithoutIssuer,
      subject,
      count: r.intOrNull('count') ?? 1,
    );
  }
  final block = PostingBlock.values.asNameMap()[wire];
  return block == null || block == PostingBlock.unreadable
      ? PostingBlocker(PostingBlock.unreadable, subject)
      : PostingBlocker(block, subject);
}

/// The till receipts an entry names, or null when it names none.
PostingReceipts? _receiptsFromJson(Object? raw) {
  if (raw == null) return null;
  final r = JsonReader.of(raw, context: 'posting receipts');
  return (first: r.string('first'), last: r.string('last'), count: r.integer('count'));
}

({Posting? posting, String document}) _postingFromJson(Object? raw) {
  final r = JsonReader.of(raw, context: 'posting');
  final currency = r.string('currency');
  final original = r.stringOrNull('original_currency');
  final documentId = r.string('document_id');
  final journalWire = r.string('journal');
  final kindWire = r.string('kind');
  final date = r.dateTime('date');
  final documentNumber = r.string('document_number');
  final valueDate = r.dateTimeOrNull('value_date');
  final bankReference = r.stringOr('bank_reference');
  final part = r.intOrNull('part') ?? 1;
  final receivedOn = r.dateTimeOrNull('received_on');
  final receipts = _receiptsFromJson(r.raw('receipts'));
  final soldOn = r.dateTimeOrNull('sold_on');
  final lines = [
    for (final l in r.list('lines'))
      _lineFromJson(JsonReader.of(l, context: 'posting line'), currency, original),
  ];
  final journal = PostingJournal.values.asNameMap()[journalWire];
  PostingKind? kind;
  for (final k in PostingKind.values) {
    if (k.wire == kindWire) kind = k;
  }
  if (journal == null || kind == null || lines.any((l) => l == null)) {
    return (posting: null, document: documentId);
  }
  return (
    posting: Posting(
      journal: journal,
      date: date,
      kind: kind,
      documentId: documentId,
      documentNumber: documentNumber,
      valueDate: valueDate,
      bankReference: bankReference,
      part: part,
      receivedOn: receivedOn,
      receipts: receipts,
      soldOn: soldOn,
      lines: [for (final l in lines) l!],
    ),
    document: documentId,
  );
}

/// The line, or null when its role is one this build does not know.
PostingLine? _lineFromJson(JsonReader r, String currency, String? original) {
  final role = BookRole.tryFromWire(r.string('role'));
  final line = (
    qualifier: r.stringOrNull('qualifier'),
    accountCode: r.string('account_code'),
    debit: AccountingAmount(currency, r.integer('debit_cents')),
    credit: AccountingAmount(currency, r.integer('credit_cents')),
    original: original == null
        ? null
        : AccountingAmount(original, r.integer('original_cents')),
  );
  return role == null
      ? null
      : PostingLine(
          role: role,
          qualifier: line.qualifier,
          accountCode: line.accountCode,
          debit: line.debit,
          credit: line.credit,
          original: line.original,
        );
}

/// #2376 (0525) — the third party of a posted document: the member of an
/// invoice or of a receipt, the supplier of a bill, by number and name. The
/// FEC's auxiliary account (CompAuxNum / CompAuxLib).
class PostingParty {
  const PostingParty({
    required this.kind,
    required this.number,
    required this.name,
  });

  factory PostingParty.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json, context: 'posting_parties');
    return PostingParty(
      kind: r.string('kind'),
      number: r.stringOr('number'),
      name: r.stringOr('name'),
    );
  }

  /// `member` or `supplier`.
  final String kind;
  final String number;
  final String name;

  /// Whether this is the supplier of a bill, not a member.
  bool get isSupplier => kind == 'supplier';
}

/// The one third party of everything sold at the till, where nobody names the
/// buyer. A file that wants a customer beside each receivable gets this one;
/// a FEC writes its name in French.
const tillCustomers = PostingParty(kind: 'member', number: 'TILL', name: 'Till customers');

/// [parties] and [tillCustomers] for each entry of [postings] that books sales
/// of the till and has no party of its own.
Map<String, PostingParty> withTillCustomers(Iterable<Posting> postings, Map<String, PostingParty> parties) => {
  for (final p in postings)
    if (p.kind.isTillSale) p.documentId: tillCustomers,
  ...parties,
};
