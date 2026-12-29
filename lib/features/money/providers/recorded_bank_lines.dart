// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bank movements as the pages show them while the app is being filmed, and the one place a page takes a movement's
// text from. Everything here runs after the matching, which reads the bank's own words: what a page suggests does not
// depend on filming, and nothing made here is stored, imported or exported.
import 'dart:convert';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;

import '../../../core/data/server_error.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/text/collation.dart';
import '../application/bank_import_preview.dart';
import '../domain/bank/bank_match.dart';
import '../domain/bank/bank_recorded_for_from_json.dart';
import '../domain/bank/bank_records.dart';
import '../domain/bank/bank_statement.dart';

/// The words of a movement a page shows. The pages take them here and nowhere else (`bank_page_texts_test`), so what
/// hides them while filming has one list of texts to cover.
abstract final class BankMovementWords {
  /// What the bank said of [line]: the other party, then the reference, else the remittance text.
  static List<String> of(StoredBankLine line) => [
    if (line.counterpartyName.isNotEmpty) line.counterpartyName,
    if (line.reference.isNotEmpty) line.reference else if (line.remittance.isNotEmpty) line.remittance,
  ];

  /// Everything the bank said of [line], each on its own: the other party, the reference and the text.
  static List<String> all(StoredBankLine line) => [
    for (final words in [line.counterpartyName, line.reference, line.remittance])
      if (words.isNotEmpty) words,
  ];

  /// What names the movement [line] of a file: the other party, else the remittance text.
  static String ofFile(BankLine line) => line.counterpartyName.isNotEmpty ? line.counterpartyName : line.remittance;

  /// What the bank wrote on the movement [line] of a file beside [ofFile]: the reference and the text, each on its own.
  /// A label that only puts the kind of the movement before the other party says nothing more and is left out.
  static List<String> besideFile(BankLine line) => [
    for (final words in [line.reference, line.remittance])
      if (words.isNotEmpty && words != ofFile(line) && !(line.kind != null && words.endsWith(ofFile(line)))) words,
  ];

  /// The other party of [line], a movement offered beside another one; none when the bank named nobody.
  static List<String> ofPair(BankPairLine line) => [if (line.counterpartyName.isNotEmpty) line.counterpartyName];
}

/// The key of the other party of a movement no person is attached to: its [account], else its [name], written one way.
String _partyKey(String account, String name) {
  final compact = account.replaceAll(RegExp(r'\s+'), '').toUpperCase();
  return compact.isNotEmpty ? 'account:$compact' : _nameKey(name);
}

/// The key of a person known by [name] alone.
String _nameKey(String name) => 'name:${foldForSearch(name.trim().replaceAll(RegExp(r'\s+'), ' '))}';

/// The supplier key of the other party of a movement by what the bank says of it, from [recordingSupplierParties] and
/// what the movements [parties] add: an account that stands beside a supplier's name once is that supplier's everywhere.
Map<String, String> _supplierParties(Map<String, String> suppliers, Iterable<({String account, String name})> parties) => {
  ...suppliers,
  for (final p in parties) _partyKey(p.account, p.name): ?suppliers[_nameKey(p.name)],
};

/// The key of the other party [account] and [name] of a movement: the supplier [suppliers] knows it as, else its own.
String _keyOfParty(Map<String, String> suppliers, String account, String name) {
  final party = _partyKey(account, name);
  return suppliers[_nameKey(name)] ?? suppliers[party] ?? party;
}

/// What the invented name of each of [suppliers] is made from, by the name the bank writes: a movement of a supplier
/// then has the name of the supplier's own page. [keys] is supplier id → key.
Map<String, String> recordingSupplierParties(Iterable<Supplier> suppliers, Map<String, String> keys) => {
  for (final s in suppliers)
    if (s.name.trim().isNotEmpty) _nameKey(s.name): keys[s.id] ?? s.id,
};

/// The key of somebody a document knows by [name] alone: the supplier of that name in [suppliers], which is
/// [recordingSupplierParties], else the name itself, so that one sender keeps one invented name.
String recordingPartyKey(Map<String, String> suppliers, String name) => _keyOfParty(suppliers, '', name);

/// The people of a set of movements read together: a name that stands in several places of them, as the other party and
/// as the payee of a payment, is one person.
class _RecordedPeople {
  _RecordedPeople(List<StoredBankLine> lines, Iterable<OpenInvoice> open, this._memberOfInvoice, Map<String, String> suppliers)
    : _open = {for (final i in open) i.id: i.memberId},
      _suppliers = _supplierParties(suppliers, [for (final l in lines) (account: l.counterpartyIban, name: l.counterpartyName)]) {
    for (final line in lines) {
      final key = _byLine[line.id] = keyOf(line);
      if (line.counterpartyName.trim().isNotEmpty) _byName.putIfAbsent(_nameKey(line.counterpartyName), () => key);
    }
  }

  final Map<String, String> _open;
  final Map<String, String> _memberOfInvoice;
  final Map<String, String> _suppliers;
  final _byLine = <String, String>{};
  final _byName = <String, String>{};

  /// The member billed by the invoice [id]; null when it is not known.
  String? memberOf(String? id) => switch (_memberOfInvoice[id] ?? _open[id]) {
    null || '' => null,
    final member => member,
  };

  /// The key of the other party of [line]: the member it is attached to, by a payment or an invoice, as in the lists of
  /// names; else the supplier it is; else its account, else its name.
  String keyOf(StoredBankLine line) {
    for (final member in [
      line.paymentMemberId,
      line.declaredPayment?.memberId,
      memberOf(line.invoiceId),
      memberOf(line.allocations.firstOrNull?.invoiceId),
    ]) {
      if (member != null && member.isNotEmpty) return member;
    }
    return _keyOfParty(_suppliers, line.counterpartyIban, line.counterpartyName);
  }

  /// The invented name of somebody known by [real] alone; [lineId] is the movement that names them, if it is one.
  String named(String real, {String? lineId}) {
    final key = _nameKey(real);
    return recordingName(_byLine[lineId] ?? _suppliers[key] ?? _byName[key] ?? key, real);
  }
}

/// [line] with every text that may name somebody replaced: the other party and its account, the references and the
/// remittance text, the customer it is attached to, and the people of what it may be matched with. An empty text stays
/// empty; ids, days, amounts, states and document numbers are the movement's.
StoredBankLine _recordedLine(StoredBankLine line, _RecordedPeople people) {
  final party = people.keyOf(line);
  final setAside = line.setAside;
  // a name without a member still has to be hidden: the movement or the payment stands for the person then
  String customer(String? memberId, String other, String real) =>
      recordingName(memberId == null || memberId.isEmpty ? other : memberId, real);
  DeclaredPayment declared(DeclaredPayment p) => p.withPayer(customer(p.memberId, p.id, p.payer));
  BankPairLine pair(BankPairLine p) => _recordedPair(p, people);
  return StoredBankLine(
    id: line.id,
    position: line.position,
    bookingDate: line.bookingDate,
    valueDate: line.valueDate,
    amountCents: line.amountCents,
    currency: line.currency,
    status: line.status,
    transactionId: recordingReference(line.transactionId),
    counterpartyName: recordingName(party, line.counterpartyName),
    counterpartyIban: recordingAccount(party, line.counterpartyIban),
    reference: recordingReference(line.reference),
    endToEndId: recordingReference(line.endToEndId),
    remittance: recordingReference(line.remittance),
    kind: line.kind,
    invoiceId: line.invoiceId,
    invoiceNumber: line.invoiceNumber,
    outgoingCandidates: [for (final c in line.outgoingCandidates) _recordedOutgoing(c, people)],
    paymentMemberId: line.paymentMemberId,
    paymentMemberName: customer(line.paymentMemberId, line.id, line.paymentMemberName),
    billPayment: line.billPayment,
    billCandidates: [for (final b in line.billCandidates) _recordedBill(b, people)],
    payout: line.payout,
    payoutCandidates: line.payoutCandidates,
    setAside: setAside == null ? null : BankSetAside(kind: setAside.kind, note: recordingReference(setAside.note)),
    declaredPayment: switch (line.declaredPayment) {
      null => null,
      final p => declared(p),
    },
    declaredCandidates: [for (final p in line.declaredCandidates) declared(p)],
    // a refund names its customer by its credit note: that stands for the person when the member is not known
    refundCandidates: [
      for (final r in line.refundCandidates)
        r.withCustomer(customer(people.memberOf(r.invoiceId), r.invoiceId, r.customer)),
    ],
    remainingCents: line.remainingCents,
    payments: [for (final p in line.payments) _recordedPayment(p, people)],
    lineBill: line.lineBill,
    pairedLine: switch (line.pairedLine) {
      null => null,
      final p => pair(p),
    },
    pairCandidates: [for (final p in line.pairCandidates) pair(p)],
    returnCandidates: [for (final p in line.returnCandidates) pair(p)],
    expectedCandidates: [for (final e in line.expectedCandidates) _recordedExpected(e, people)],
    // the name on an invoice stands for the person when the member is not known
    allocations: [
      for (final a in line.allocations) a.withCustomer(customer(a.memberId, a.invoiceId, a.customer)),
    ],
    creditLeftCents: line.creditLeftCents,
    leftOnLineCents: line.leftOnLineCents,
    refund: line.refund,
    supplierMoney: line.supplierMoney.called(people.named),
    tillMoney: line.tillMoney,
    booked: line.booked.withoutWords,
  );
}

/// The refusal [error] as a recording may show it: whoever the movement is recorded for has the name the lists give
/// that customer, and no name when the server does not say who it is. Every other error is as it was.
Object recordingBankRefusal(Object error) {
  final recorded = bankRecordedForFromJson(serverErrorDetails(error));
  if (recorded == null) return error;
  // Without its cause: that is the server's own error, with the real name in it.
  return Refusal(
    code: serverErrorCode(error),
    message: serverErrorMessage(error),
    details: jsonEncode({
      'reason': 'recorded_for',
      'member_id': recorded.memberId,
      'customer': recorded.memberId.isEmpty ? '' : recordingName(recorded.memberId, recorded.customer),
    }),
  );
}

/// The movement [p] of another line with its other party replaced.
BankPairLine _recordedPair(BankPairLine p, _RecordedPeople people) => BankPairLine(
  id: p.id,
  statementId: p.statementId,
  valueDate: p.valueDate,
  amountCents: p.amountCents,
  account: p.account,
  counterpartyName: people.named(p.counterpartyName, lineId: p.id),
  kind: p.kind,
);

/// The payment [c] reported as made with who got it and its reference replaced.
OutgoingCandidate _recordedOutgoing(OutgoingCandidate c, _RecordedPeople people) => OutgoingCandidate(
  id: c.id,
  amountCents: c.amountCents,
  paidOn: c.paidOn,
  reference: recordingReference(c.reference),
  payee: people.named(c.payee),
);

/// The payment [p] a movement out carries with who got it and its reference replaced.
BankLinePayment _recordedPayment(BankLinePayment p, _RecordedPeople people) => BankLinePayment(
  id: p.id,
  amountCents: p.amountCents,
  payee: people.named(p.payee),
  reference: recordingReference(p.reference),
  billPayment: p.billPayment,
);

/// The open bill [b] with its supplier, the movement's other party, replaced.
BillCandidate _recordedBill(BillCandidate b, _RecordedPeople people) => BillCandidate(
  obligationId: b.obligationId,
  revision: b.revision,
  supplier: people.named(b.supplier),
  reference: b.reference,
  dueOn: b.dueOn,
  amountCents: b.amountCents,
  remainingCents: b.remainingCents,
  ibanMatches: b.ibanMatches,
);

/// What a contract expects, [e] and its partner, with the supplier replaced.
ExpectedOccurrence _recordedExpected(ExpectedOccurrence e, _RecordedPeople people) => ExpectedOccurrence(
  id: e.id,
  dueOn: e.dueOn,
  amountCents: e.amountCents,
  supplierId: e.supplierId,
  supplier: people.named(e.supplier),
  termKind: e.termKind,
  label: e.label,
  namedBy: e.namedBy,
  fit: e.fit,
  differenceCents: e.differenceCents,
  partner: switch (e.partner) {
    null => null,
    final p => _recordedExpected(p, people),
  },
);

/// The open invoice [i] under the name the lists give its customer.
OpenInvoice _recordedInvoice(OpenInvoice i) => OpenInvoice(
  id: i.id,
  number: i.number,
  memberId: i.memberId,
  memberName: recordingName(i.memberId.isEmpty ? i.id : i.memberId, i.memberName),
  currency: i.currency,
  issuedAt: i.issuedAt,
  dueCents: i.dueCents,
  frozenQrr: i.frozenQrr,
  frozenRf: i.frozenRf,
);

/// The suggestion [s] with its invoice under the invented name.
BankMatchSuggestion? _recordedSuggestion(BankMatchSuggestion? s) =>
    s == null ? null : BankMatchSuggestion(_recordedInvoice(s.invoice), s.basis);

/// The matched list [work] as a recording may show it: the same movements with the same suggestions, everybody in them
/// replaced. [memberOfInvoice] is who each invoice bills, for a movement whose invoice is no longer open; [suppliers] is
/// [recordingSupplierParties].
///
/// A bill recorded from a movement starts with its amount and day alone: its text would be saved, so neither the
/// bank's words nor invented ones stand in it.
BankWorkList recordingBankWork(
  BankWorkList work, {
  Map<String, String> memberOfInvoice = const {},
  Map<String, String> suppliers = const {},
}) {
  final people = _RecordedPeople([for (final i in work.items) i.line], work.open, memberOfInvoice, suppliers);
  BankWorkItem shown(BankWorkItem item) {
    final bill = item.suggestedBill;
    final proposal = item.billProposal;
    return BankWorkItem(
      _recordedLine(item.line, people),
      [for (final s in item.suggestions) ?_recordedSuggestion(s)],
      _recordedSuggestion(item.sureMatch),
      suggestedBill: bill == null ? null : (bill: _recordedBill(bill.bill, people), basis: bill.basis),
      billProposal: proposal == null
          ? null
          : BankBillProposal(lineId: proposal.lineId, grossCents: proposal.grossCents, day: proposal.day, currency: proposal.currency),
    );
  }

  return BankWorkList.matched([for (final i in work.items) shown(i)], [for (final i in work.open) _recordedInvoice(i)]);
}

/// The [preview] of a file as a recording may show it: what it proposes and already holds is what was found in the
/// file; what is imported is the file, never this. [suppliers] is [recordingSupplierParties].
BankImportPreview recordingBankPreview(BankImportPreview preview, {Map<String, String> suppliers = const {}}) {
  final known = _supplierParties(suppliers, [
    for (final l in preview.lines) (account: l.line.counterpartyIban, name: l.line.counterpartyName),
  ]);
  return BankImportPreview(
    statement: preview.statement,
    account: preview.account,
    check: preview.check,
    lines: [
      for (final l in preview.lines)
        BankPreviewLine(
          _recordedFileLine(l.line, known),
          proposal: _recordedSuggestion(l.proposal),
          alreadyImported: l.alreadyImported,
        ),
    ],
  );
}

/// The movement [l] of a file with its texts replaced, its other party under the name the imported movement gets.
BankLine _recordedFileLine(BankLine l, Map<String, String> suppliers) {
  final party = _keyOfParty(suppliers, l.counterpartyIban, l.counterpartyName);
  return BankLine(
    position: l.position,
    bookingDate: l.bookingDate,
    valueDate: l.valueDate,
    amountCents: l.amountCents,
    currency: l.currency,
    transactionId: recordingReference(l.transactionId),
    counterpartyName: recordingName(party, l.counterpartyName),
    counterpartyIban: recordingAccount(party, l.counterpartyIban),
    reference: recordingReference(l.reference),
    endToEndId: recordingReference(l.endToEndId),
    remittance: recordingReference(l.remittance),
    kind: l.kind,
  );
}

/// The bank lines of a purchase as a recording may show them; [suppliers] is [recordingSupplierParties].
PurchaseBankLines recordingPurchaseBankLines(PurchaseBankLines lines, {Map<String, String> suppliers = const {}}) {
  PurchaseBankLine shown(PurchaseBankLine l) => PurchaseBankLine(
    id: l.id,
    statementId: l.statementId,
    bookingDate: l.bookingDate,
    amountCents: l.amountCents,
    currency: l.currency,
    counterpartyName: recordingName(_keyOfParty(suppliers, '', l.counterpartyName), l.counterpartyName),
    reference: recordingReference(l.reference),
    paidCents: l.paidCents,
  );
  return PurchaseBankLines(
    from: switch (lines.from) {
      null => null,
      final l => shown(l),
    },
    paidBy: [for (final l in lines.paidBy) shown(l)],
  );
}

/// Whether [row], the first row of a spreadsheet, is a movement and not a row of headings: a movement always holds a
/// day and an amount, so one of its cells has a digit.
bool holdsBankMovement(List<String> row) => row.any((cell) => cell.contains(RegExp(r'\d')));
