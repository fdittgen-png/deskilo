// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which open invoice a movement of money in may settle, and why. The
// strongest reason first: the structured reference the payer typed (the
// invoice's Swiss QR reference or its ISO 11649 `RF` creditor reference,
// each the one frozen at issue, or for an older invoice derived from its
// number exactly as the invoice prints it), then the invoice number written in the remittance text, then the
// same amount from a payer whose name is the member's, issued within the
// space's window before the movement. A suggestion is only ever a
// suggestion: a person confirms it, and the server checks it again. Pure
// Dart.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:meta/meta.dart';

import '../invoice_balance.dart';
import 'bank_records.dart';
import 'structured_reference.dart';

/// Why an invoice is suggested for a movement, strongest first.
enum BankMatchBasis {
  /// The movement's reference is the invoice's QR reference.
  qrReference,

  /// The movement's reference is the invoice's `RF` creditor reference.
  creditorReference,

  /// The invoice number is written in the movement's text.
  invoiceNumber,

  /// Same amount, a payer named like the member, issued within the window.
  amount;

  /// A reference the payer copied from the invoice, not a resemblance.
  bool get isStructured => this == qrReference || this == creditorReference;

  /// The movement's own words name the invoice, by a reference or its number.
  bool get isNamed => this != amount;
}

/// What is still owed on one invoice.
@immutable
class OpenInvoice {
  const OpenInvoice({
    required this.id,
    required this.number,
    required this.memberName,
    required this.currency,
    required this.issuedAt,
    required this.dueCents,
    this.memberId = '',
    this.frozenQrr,
    this.frozenRf,
  });

  final String id;
  final String number;

  /// #2380 — the QRR frozen at issue (0677); null on an older invoice.
  final String? frozenQrr;

  /// #5209 — the creditor reference frozen at issue; null on an older
  /// invoice, which is found by the one derived from its number.
  final String? frozenRf;

  /// The customer billed, by the id the lists of names know it under.
  final String memberId;
  final String memberName;
  final String currency;
  final DateTime issuedAt;

  /// What is still due: the total less what was paid of it and what its
  /// credit notes took off.
  final int dueCents;
}

/// The invoices of [invoices] that still wait for money, with what each
/// still owes: not void, not a credit note, not carried by a settlement,
/// not written off, and not settled by its payment and its credit notes. A match awaiting the validators holds its invoice.
List<OpenInvoice> openInvoices(
  Iterable<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
) => [
  for (final i in invoices)
    if (!i.isVoided && i.totalCents > 0 && i.settledByInvoiceId == null)
      if (_stillDue(i, matches[i.id], invoices, matches) case final due? when due > 0)
        OpenInvoice(
          id: i.id,
          number: i.number,
          memberId: i.memberId,
          memberName: i.memberName,
          currency: i.currency,
          issuedAt: i.issuedAt,
          dueCents: due,
          frozenQrr: switch (i.legalSnapshot?['qrr']) {
            final String q when isValidQrr(q) => q,
            _ => null,
          },
          frozenRf: frozenRfOf(i.legalSnapshot),
        ),
];

/// What a movement may still settle of [invoice]: its balance, less what the
/// credit notes among [invoices] took off. Null while a payment of it waits
/// for its approval: it is settled by that one, not by a second.
int? _stillDue(
  Invoice invoice,
  InvoiceMatch? match,
  Iterable<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
) => match != null && match.pending
    ? null
    : invoiceBalanceOf(invoice, match, all: invoices, matches: matches).remainingCents;

/// One invoice a movement may settle, and why.
@immutable
class BankMatchSuggestion {
  const BankMatchSuggestion(this.invoice, this.basis);

  final OpenInvoice invoice;
  final BankMatchBasis basis;
}

/// The open invoices prepared once for many movements: their references
/// and numbers computed a single time, by currency.
class _OpenIndex {
  _OpenIndex(List<OpenInvoice> open) {
    for (final i in open) {
      (byCurrency[i.currency] ??= []).add(i);
      // #2380 — the reference the invoice printed: the one frozen at issue,
      // or, for an invoice older than 0677, the one derived from its number.
      if (i.frozenQrr ?? qrrReferenceOf(i.number) case final r?) {
        (byQr[r] ??= []).add(i);
      }
      if (i.frozenRf ?? scorReferenceOf(i.number) case final r?) {
        (byRf[r] ??= []).add(i);
      }
      final n = i.number.trim().toUpperCase();
      if (n.isNotEmpty && n.contains(RegExp('[0-9]'))) numbers[i.id] = n;
    }
  }

  final byCurrency = <String, List<OpenInvoice>>{};
  final byQr = <String, List<OpenInvoice>>{};
  final byRf = <String, List<OpenInvoice>>{};
  final numbers = <String, String>{};

  List<BankMatchSuggestion> suggest(StoredBankLine line, int windowDays) {
    final matchable =
        line.isMoneyIn &&
        (line.status == BankLineStatus.open ||
            line.status == BankLineStatus.recorded);
    if (!matchable) return const [];
    final candidates = byCurrency[line.currency] ?? const <OpenInvoice>[];
    if (candidates.isEmpty) return const [];
    final reference = _referenceOf(line);
    final found = <String, BankMatchSuggestion>{};
    void add(OpenInvoice invoice, BankMatchBasis basis) => found.putIfAbsent(
      invoice.id,
      () => BankMatchSuggestion(invoice, basis),
    );
    if (reference.isNotEmpty) {
      final (named, basis) = isQrReference(reference)
          ? (byQr[reference], BankMatchBasis.qrReference)
          : isCreditorReference(reference)
          ? (byRf[reference], BankMatchBasis.creditorReference)
          : (null, BankMatchBasis.qrReference);
      for (final i in named ?? const <OpenInvoice>[]) {
        if (i.currency == line.currency) add(i, basis);
      }
    }
    final text = _textOf(line);
    for (final i in candidates) {
      final n = numbers[i.id];
      if (n != null && _names(text, n)) add(i, BankMatchBasis.invoiceNumber);
    }
    final b = line.bookingDate;
    final earliest = DateTime.utc(b.year, b.month, b.day - windowDays);
    final payer = _nameWords(line.counterpartyName);
    for (final i in candidates) {
      final issued = DateTime.utc(
        i.issuedAt.year,
        i.issuedAt.month,
        i.issuedAt.day,
      );
      if (i.dueCents == line.amountCents &&
          !issued.isBefore(earliest) &&
          !issued.isAfter(line.bookingDate) &&
          payer.intersection(_nameWords(i.memberName)).isNotEmpty) {
        add(i, BankMatchBasis.amount);
      }
    }
    return found.values.toList()
      ..sort((a, b) => a.basis.index.compareTo(b.basis.index));
  }
}

/// The one invoice [line] surely pays, by its own words: the only one its
/// structured reference names or, without one, the only one whose number
/// stands in the text, and exactly what that invoice still owes. This is what
/// a person may confirm for many movements at once. Null when it names none
/// or several, when the amount differs, or when a part of the movement is
/// used already: then the person decides, one by one.
///
/// The one place that says what a sure match is: never a second ranking.
BankMatchSuggestion? sureBankMatch(
  StoredBankLine line,
  List<BankMatchSuggestion> suggestions,
) {
  if (line.allocations.isNotEmpty) return null;
  final named = [
    for (final s in suggestions)
      if (s.basis.isNamed) s,
  ];
  final structured = [
    for (final s in named)
      if (s.basis.isStructured) s,
  ];
  // A reference is checked by its own digits, so it outweighs a number beside it.
  final only = (structured.isEmpty ? named : structured).singleOrNull;
  return only != null && only.invoice.dueCents == line.amountCents ? only : null;
}

/// One movement of the work list with what it may settle, computed once
/// per load of its statement from the bank's own words. A page that shows
/// other words changes [line] afterwards, never what was found.
@immutable
class BankWorkItem {
  const BankWorkItem(this.line, this.suggestions, this.sureMatch, {this.suggestedBill, this.billProposal});

  final StoredBankLine line;
  final List<BankMatchSuggestion> suggestions;

  /// The one invoice it names for exactly what that one owes, when no other
  /// movement of the list names it too; null otherwise.
  final BankMatchSuggestion? sureMatch;

  /// The bill suggested for money out, and why; null when none or several fit.
  final ({BillCandidate bill, BillMatchBasis basis})? suggestedBill;

  /// What a supplier's bill recorded from money out starts with; null for money in.
  final BankBillProposal? billProposal;
}

/// The work list of a statement: every movement with its suggestions,
/// the open invoices prepared once; and [open] itself, the dialogs' list.
@immutable
class BankWorkList {
  BankWorkList(List<StoredBankLine> lines, this.open, {required int windowDays})
    : items = _items(lines, open, windowDays);

  /// A list matched before: [items] and [open] as a page shows them.
  const BankWorkList.matched(this.items, this.open);

  final List<OpenInvoice> open;
  final List<BankWorkItem> items;

  static List<BankWorkItem> _items(
    List<StoredBankLine> lines,
    List<OpenInvoice> open,
    int windowDays,
  ) {
    final index = _OpenIndex(open);
    final found = [for (final l in lines) index.suggest(l, windowDays)];
    // How many movements name each invoice: with two, which one pays it is the person's to say.
    final named = <String, int>{};
    for (final s in found.expand((s) => s)) {
      if (s.basis.isNamed) named.update(s.invoice.id, (n) => n + 1, ifAbsent: () => 1);
    }
    BankWorkItem item(StoredBankLine l, List<BankMatchSuggestion> s) {
      final sure = sureBankMatch(l, s);
      return BankWorkItem(
        l,
        s,
        named[sure?.invoice.id] == 1 ? sure : null,
        suggestedBill: suggestedBill(l.billCandidates, amountCents: l.amountCents, counterpartyName: l.counterpartyName),
        billProposal: l.isMoneyIn ? null : BankBillProposal.of(l),
      );
    }

    return [for (final (n, l) in lines.indexed) item(l, found[n])];
  }

  /// The movements a person may confirm in one press.
  List<BankWorkItem> get sureBatch => [
    for (final item in items)
      if (item.sureMatch != null) item,
  ];
}

/// Whether [text] (upper case) names [number] (upper case) as a whole
/// word: a number inside a longer one ("2026-00421" for "2026-0042") does
/// not count.
bool _names(String text, String number) {
  bool alnum(int c) =>
      (c >= 48 && c <= 57) || (c >= 65 && c <= 90);
  for (var at = text.indexOf(number); at >= 0; at = text.indexOf(number, at + 1)) {
    final end = at + number.length;
    final before = at == 0 || !alnum(text.codeUnitAt(at - 1));
    final after = end == text.length || !alnum(text.codeUnitAt(end));
    if (before && after) return true;
  }
  return false;
}

/// The shortest word of a name that tells two people apart; shorter ones
/// ("de", "SA", initials) are shared by too many.
const int _nameWordMin = 3;

/// A heuristic of the suggestion by amount, not configuration: words that
/// name a company's legal form, not who it is, so two companies sharing
/// one are not taken for one payer. A missed form only adds a suggestion a
/// person still confirms; it never matches anything by itself.
const Set<String> _legalFormWords = {
  'SARL', 'SAS', 'SASU', 'EURL', 'GMBH', 'LTD', 'LLC', 'INC', 'SRL', 'SPRL',
  'BVBA', 'SPA', 'SNC',
};

/// The words of a name that tell a payer apart, case aside: "M. DUPONT
/// JEAN" and "Jean Dupont" share DUPONT and JEAN.
Set<String> _nameWords(String name) => {
  for (final w in name.toUpperCase().split(RegExp(r'[^\p{L}0-9]+', unicode: true)))
    if (w.length >= _nameWordMin && !_legalFormWords.contains(w)) w,
};

/// One movement of a confirmed batch and what became of it: the state it has
/// now, or in [error] why it was not saved.
typedef BankBatchLine = ({BankWorkItem item, BankLineStatus? status, Object? error});

/// The amounts of [batch] added per currency, never across them.
Map<String, int> bankBatchTotals(List<BankWorkItem> batch) {
  final totals = <String, int>{};
  for (final item in batch) {
    totals.update(
      item.line.currency,
      (sum) => sum + item.line.amountCents,
      ifAbsent: () => item.line.amountCents,
    );
  }
  return totals;
}

/// The structured reference [line] carries, or the one in its text; empty when it has none.
String _referenceOf(StoredBankLine line) =>
    line.reference.isNotEmpty ? line.reference : structuredReferenceIn(line.remittance) ?? '';

/// Everything the payer wrote on [line], as document numbers are looked for in it.
String _textOf(StoredBankLine line) => '${line.remittance} ${line.reference} ${line.endToEndId}'.toUpperCase();

/// Whether the text of [line] holds the document number [number] as a word of its own. A number without a digit is no
/// document number: it would be found in any sentence.
bool bankTextNames(StoredBankLine line, String number) {
  final n = number.trim().toUpperCase();
  return n.contains(RegExp('[0-9]')) && _names(_textOf(line), n);
}

/// Whether [line] carries the structured reference that [invoice] printed.
bool bankReferenceNames(StoredBankLine line, OpenInvoice invoice) {
  final reference = _referenceOf(line);
  if (isQrReference(reference)) return (invoice.frozenQrr ?? qrrReferenceOf(invoice.number)) == reference;
  if (isCreditorReference(reference)) return (invoice.frozenRf ?? scorReferenceOf(invoice.number)) == reference;
  return false;
}

/// Whether the name the bank gives for [line] shares a word with [customerName]. It is a resemblance: two customers can
/// both have it, so a list is grouped by the customer's id and never by this.
bool bankPayerResembles(StoredBankLine line, String customerName) =>
    _nameWords(line.counterpartyName).intersection(_nameWords(customerName)).isNotEmpty;
