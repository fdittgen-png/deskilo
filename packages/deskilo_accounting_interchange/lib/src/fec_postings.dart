// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2365 — the FEC of an issuer that keeps a local book: the posting engine's
// entries (`compute_postings`), one row per line, on the book's own chart.
// Nothing is derived around the engine: the journals, the accounts, the
// pending tax and the purchases are what the engine booked.
//
//   * JournalCode is the posting's journal (VE, BQ, HA, OD).
//   * EcritureNum comes from the DOCUMENT it books (#927), never from a
//     per-file counter: `<journal>-<document>`, and `-2`, `-3`... for a
//     second entry of the same document in the same journal
//     ([postedEntryNumbers]). Inside one
//     fiscal year a number names one entry; every line of the entry
//     carries it.
//   * The dates are three facts: EcritureDate is the day the entry was
//     booked, PieceDate the date of its supporting piece (the value date of
//     the bank statement line a receipt was reconciled with, #2380; the
//     entry's date otherwise) and ValidDate is the entry's, never derived
//     from either. PieceRef is that line's reference when it has one.
//   * A receivable or payable line (customers, suppliers) is lettered with
//     its document when that document's lines on the account balance in the
//     file; DateLet is then the date of the last of them
//     ([withLetteringDates]). An open balance stays unlettered.
//   * A receivable or payable line keeps the collective account in
//     CompteNum and names its third party in the auxiliary columns: the
//     collective's root followed by the member's or supplier's number
//     (`411M0001`, `4014`), as the French importers expect. A line whose
//     party has no usable number stops the file and is named: a FEC
//     without its auxiliary accounts is refused on import.
//   * An entry in another currency than the book's is written in the
//     book's currency at the document's recorded rate, the original amount
//     in Montantdevise / Idevise. Without a recorded rate the file is not
//     written.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'customer_id_rule.dart';
import 'fec.dart';
import 'fec_lettering.dart';
import 'posted_entry_numbers.dart';

// The FEC is a French file: its labels are French, as the arrêté reads them.
const _kindLabels = {
  PostingKind.invoice: 'Facture',
  PostingKind.creditNote: 'Avoir',
  PostingKind.receipt: 'Encaissement',
  PostingKind.refund: 'Remboursement',
  PostingKind.writeOff: 'Créance irrécouvrable',
  PostingKind.expense: 'Dépense',
  PostingKind.supplierBill: 'Facture fournisseur',
  PostingKind.supplierBillWithdrawn: 'Facture fournisseur retirée',
  PostingKind.supplierCreditNote: 'Avoir fournisseur',
  PostingKind.supplierPayment: 'Règlement fournisseur',
  PostingKind.vatRelease: 'TVA exigible',
  PostingKind.memberReceipt: 'Note de frais',
  PostingKind.reimbursement: 'Remboursement de frais',
  PostingKind.acquisitionTax: 'Autoliquidation TVA',
  PostingKind.bankCost: "Charge d'un mouvement bancaire",
  PostingKind.bankIncome: "Produit d'un mouvement bancaire",
  PostingKind.ownMoneyIn: "Apport de l'exploitant ou d'un associé",
  PostingKind.ownMoneyOut: "Prélèvement de l'exploitant ou d'un associé",
  PostingKind.tillDay: 'Journée de caisse',
  PostingKind.tillCorrection: 'Correction de caisse',
  PostingKind.tillRefund: 'Remboursement de caisse',
  PostingKind.tillPayment: 'Encaissement en caisse',
  PostingKind.tillPaymentReversed: 'Encaissement en caisse annulé',
  PostingKind.tillDeposit: 'Remise d’espèces en banque',
  PostingKind.tillCards: 'Encaissements par carte en banque',
};

/// CompAuxLib of what is sold at the till to customers nobody names.
const _tillCustomersName = 'Clients de la caisse';

/// What the till adds to EcritureLib: the tickets a day sums up, and the day
/// of a sale that is booked later. '' for an entry that has neither.
String _tillText(Posting p) => [
  if (p.receipts case final r?)
    r.count == 1 ? ', ticket ${r.first}' : ', tickets ${r.first} à ${r.last} (${r.count})',
  if (p.soldOn case final day?) ', vendu le ${dmy(day, separator: '.')}',
].join();

/// The name of [party] in the file; '' without one.
String _nameOf(PostingParty? party) =>
    identical(party, tillCustomers) ? _tillCustomersName : party?.name ?? '';

const _lettered = {BookRole.customers, BookRole.suppliers};

/// The plan comptable names its collective accounts by their first three
/// digits (411 customers, 401 suppliers): the auxiliary account of a third
/// party starts with them.
const _collectiveRootLength = 3;

/// Why a posted FEC was not written.
enum FecBlock {
  /// A receivable or payable line's party has no number that makes a
  /// valid auxiliary account, or two parties would share one.
  partyCode,

  /// An entry in a foreign currency has no recorded exchange rate.
  missingRate,

  /// The book is kept in a currency other than the euro, which the FEC
  /// is denominated in (#3184); the subject is that currency.
  currency,
}

class FecBlocker {
  const FecBlocker(this.block, this.subject);
  final FecBlock block;

  /// The party (`name (number)`) or the document (`number (currency)`).
  final String subject;

  @override
  bool operator ==(Object other) =>
      other is FecBlocker && other.block == block && other.subject == subject;

  @override
  int get hashCode => Object.hash(block, subject);

  @override
  String toString() => 'FecBlocker(${block.name}: $subject)';
}

/// A posted FEC: the file, or every blocker that stopped it (the file is
/// then empty: nothing is written around a blocker).
typedef PostedFecResult = ({String file, List<FecBlocker> blockers});

/// The auxiliary account of a party numbered [number] under the
/// collective account [collective]: the collective's root and the number
/// in capitals without separators, when [rule] admits it; null otherwise.
String? fecAuxAccount(String collective, String number, CustomerIdRule rule) {
  final code = rule.admit(number);
  if (code == null) return null;
  final root = collective.length < _collectiveRootLength
      ? collective
      : collective.substring(0, _collectiveRootLength);
  return '$root$code';
}

/// The FEC file of [postings] (in the engine's order), the accounts named
/// by [accountNames] (code → name; the code where the chart has none).
///
/// [parties] names the third party of each document; [partyRule] is what a
/// party's number may look like (the FEC target's customer id rule). An
/// entry whose currency is not the book's [currency] is converted at its
/// document's rate in that currency's rates. Every party and document that
/// stops the file is named in the result's blockers. A book kept in another
/// currency than the euro is refused whole. [journals] name the journals
/// supplied by the exporting business.
PostedFecResult buildFecFromPostings(
  List<Posting> postings, {
  required Map<String, String> accountNames,
  Map<String, PostingParty> parties = const {},
  CustomerIdRule partyRule = const CustomerIdRule(),
  ({String code, Map<String, FxRate> rates})? currency,
  required FecJournals journals,
}) {
  final functionalCurrency = currency?.code;
  if (functionalCurrency != null && !isEuroFormatCurrency(functionalCurrency)) {
    return (
      file: '',
      blockers: [FecBlocker(FecBlock.currency, functionalCurrency)],
    );
  }
  final file = _PostedFec(
    accountNames: accountNames,
    parties: parties,
    partyRule: partyRule,
    books: journals,
  );
  final rows = file.rows(
    postings,
    functionalCurrency,
    currency?.rates ?? const {},
  );
  if (file.blockers.isNotEmpty) {
    return (file: '', blockers: file.blockers.toList());
  }
  return (file: fecText(withLetteringDates(rows)), blockers: const []);
}

class _PostedFec {
  _PostedFec({
    required this.accountNames,
    required this.parties,
    required this.partyRule,
    required this.books,
  });

  final Map<String, String> accountNames;

  /// #3470 — the business's journals.
  final FecJournals books;
  final Map<String, PostingParty> parties;
  final CustomerIdRule partyRule;
  final blockers = <FecBlocker>{};
  final _auxOwners = <String, String>{};

  static String _clean(String text) =>
      text.replaceAll(RegExp(r'[\t\r\n]+'), ' ').trim();

  static String _amount(AccountingAmount a) =>
      minorToText(a.minor, a.currency, decimalSeparator: ',');

  /// PieceRef: the bank's reference of the statement line an entry was
  /// reconciled with (#2380), the document's own reference otherwise.
  static String _pieceRef(Posting p) =>
      p.bankReference.isNotEmpty ? p.bankReference : _reference(p);

  static String _reference(Posting p) => p.documentNumber.isNotEmpty
      ? p.documentNumber
      : p.documentId.substring(0, p.documentId.length.clamp(0, 8));

  /// The balance of each document's lines on each lettered account.
  static Map<String, int> _openBalances(List<Posting> postings) {
    final open = <String, int>{};
    for (final p in postings) {
      for (final l in p.lines) {
        if (!_lettered.contains(l.role)) continue;
        final key = '${l.accountCode}|${_reference(p)}';
        open[key] = (open[key] ?? 0) + l.debit.minor - l.credit.minor;
      }
    }
    return open;
  }

  /// The auxiliary account of [p]'s party under [l]'s collective; a
  /// party without one, or sharing one with another party, is a blocker.
  String _auxOf(Posting p, PostingLine l) {
    final party = parties[p.documentId];
    final aux = party == null
        ? null
        : fecAuxAccount(l.accountCode, party.number, partyRule);
    final owner = '${party?.kind}:${party?.number}';
    if (aux == null || (_auxOwners[aux] ??= owner) != owner) {
      blockers.add(
        FecBlocker(
          FecBlock.partyCode,
          party == null ? _reference(p) : '${party.name} (${party.number})',
        ),
      );
      return '';
    }
    return aux;
  }

  List<List<String>> rows(
    List<Posting> postings,
    String? functional,
    Map<String, FxRate> rates,
  ) {
    final open = _openBalances(postings);
    final numbers = postedEntryNumbers(
      postings,
      (p) => '${journalFor(books, p.journal).code}-${_reference(p)}',
    );
    final rows = <List<String>>[];
    for (final p in postings) {
      final lines = inBookCurrency(p, functional, rates[p.documentId]);
      if (lines == null) {
        blockers.add(
          FecBlocker(
            FecBlock.missingRate,
            '${_reference(p)} (${p.lines.first.debit.currency})',
          ),
        );
        continue;
      }
      for (final (line, original) in lines) {
        rows.add(_row(p, numbers[p]!, line, original, open));
      }
    }
    return rows;
  }

  List<String> _row(
    Posting p,
    String number,
    PostingLine l,
    AccountingAmount? original,
    Map<String, int> open,
  ) {
    final ref = _reference(p);
    final third = _lettered.contains(l.role);
    final letter = third && open['${l.accountCode}|$ref'] == 0;
    return [
      journalFor(books, p.journal).code,
      journalFor(books, p.journal).label,
      number,
      ymd(p.date),
      l.accountCode,
      _clean(accountNames[l.accountCode] ?? l.accountCode),
      if (third) _auxOf(p, l) else '',
      _clean(third ? _nameOf(parties[p.documentId]) : ''),
      _clean(_pieceRef(p)),
      // PieceDate: the piece's own date, the statement line's value date
      // when the entry is reconciled with one (#2380); EcritureDate and
      // ValidDate stay the entry's.
      ymd(p.valueDate ?? p.date),
      _clean(withReceivedOn('${_kindLabels[p.kind] ?? p.kind.wire} $ref${_tillText(p)}', p.receivedOn, 'reçu le')),
      _amount(l.debit),
      _amount(l.credit),
      if (letter) ref else '',
      // DateLet: filled from the lettering group.
      '',
      ymd(p.date),
      if (original == null) '' else _amount(original),
      original?.currency ?? '',
    ];
  }
}

/// The lines of [p] in [functional] currency, each with its original
/// amount when it was converted (null when the entry is already in the
/// book's currency); null when it needs a [rate] and has none. An entry the
/// engine already converted at its document's recorded rate carries its
/// originals on its lines. The entry stays balanced (`postingAtRate`).
List<(PostingLine, AccountingAmount?)>? inBookCurrency(
  Posting p,
  String? functional,
  FxRate? rate,
) {
  final currency = p.lines.isEmpty ? null : p.lines.first.debit.currency;
  if (functional == null || currency == null || currency == functional) {
    return [for (final l in p.lines) (l, l.original)];
  }
  if (rate == null ||
      rate.base.toUpperCase() != currency ||
      rate.quote.toUpperCase() != functional) {
    return null;
  }
  return [for (final l in postingAtRate(p, rate).lines) (l, l.original)];
}
