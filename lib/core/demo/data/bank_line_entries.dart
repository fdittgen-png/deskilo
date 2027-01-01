// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A cost, the fee of the bank or an income booked from a movement of the Demo's bank, its taking back, and what an
// equal movement ended as last time: with the refusals of book_bank_line_v1, unbook_bank_line_v1 and bank_line_last_time_v1.
import '../../codes/dk_code.dart';
import 'bank_line_receipts.dart';
import 'bank_unmatch_in.dart' show demoBooksClosedOn;
import 'demo_bank_domain.dart';
import 'demo_money.dart';

/// A rate of the business an entry may be booked with: its percent and the share of its tax that is deductible.
typedef DemoEntryRate = ({String id, double percent, double deductiblePct});

/// The entries of a movement, over the Demo's bank repository.
mixin DemoBankLineEntries implements BankStatementRepository {
  DemoMoney get money;
  DateTime get today;
  DateTime? get booksClosedThrough;
  Iterable<StoredBankLine> get allLines;
  bool Function() get mayUnmatch;
  bool Function() get mayPaySuppliers;
  String Function() get actingMemberId;
  String customerName(String memberId);
  String newId(String kind);
  String statementOf(String lineId);
  StoredBankLine lineOf(String lineId);
  int leftOnLine(StoredBankLine line);
  BankLineStatus refreshParts(String lineId);
  BankLineStatus changeLine(String lineId, StoredBankLine Function(StoredBankLine line) change);

  /// The categories of the business, wired by the space.
  Future<List<ExpenseCategory>> Function() entryCategories = () async => const [];

  /// The rates an entry may be booked with, wired by the space: none while the business does not deduct input tax.
  Future<List<DemoEntryRate>> Function() entryRates = () async => const [];

  /// The account of the books own money goes to on a day, wired by the space: none is needed while it keeps no books.
  Future<BankOwnAccount> Function({required bool isMoneyIn, required DateTime day}) ownMoneyAccount =
      ({required isMoneyIn, required day}) async => const BankOwnAccount(asked: false);

  /// Refuses a cost of so many cents that a second person must approve, wired by the space.
  Future<void> Function(int cents) requireCostAlone = (_) async {};

  /// What each request booked or took back, with the answer it got.
  final entryRequests = <String, ({String content, BankLineStatus status})>{};

  /// The movement [lineId] for who may decide it; the same refusal for an unknown one and for a missing right.
  StoredBankLine _mine(String lineId) {
    final line = allLines.where((l) => l.id == lineId).firstOrNull;
    if (line == null || !(line.isMoneyIn ? mayUnmatch() : mayPaySuppliers())) {
      demoBankRefuse(DkCode.dkn01, 'you may not do this for the bank statements');
    }
    return line;
  }

  /// The answer request [requestId] got before, or null for a new one; an id used for something else is refused.
  BankLineStatus? _done(String requestId, String content) {
    final done = entryRequests[requestId];
    if (done != null && done.content != content) {
      demoBankRefuse(DkCode.dkg30, 'this request id was already used for a different request');
    }
    return done?.status;
  }

  /// Refuses a movement that has another end, or waits for a decision; one set aside as private alone may become
  /// [ownMoney].
  void _requireBookable(StoredBankLine line, {bool ownMoney = false}) {
    switch (line.status) {
      case BankLineStatus.review || BankLineStatus.duplicate:
        demoBankRefuse(DkCode.dkb02, 'this movement is to review, or a duplicate: nothing is booked from it');
      case BankLineStatus.setAside
          when ownMoney && line.setAside?.kind == BankSetAsideKind.private && line.pairedLine == null:
        break;
      case BankLineStatus.payout || BankLineStatus.setAside:
        demoBankRefuse(DkCode.dkb01, 'this movement was decided meanwhile: reopen it first');
      case BankLineStatus.pending:
        demoBankRefuse(DkCode.dkb01, 'a match of this movement awaits its validation: decide it there first');
      case BankLineStatus.open || BankLineStatus.recorded || BankLineStatus.matched || BankLineStatus.reconciled:
        break;
    }
    if (line.supplierMoney.refunds.isNotEmpty) {
      demoBankRefuse(DkCode.dkb01, 'this movement carries the refund of a supplier: undo that first');
    }
  }

  /// [line] no longer set aside, as own money is booked from it.
  StoredBankLine _asOpen(StoredBankLine line) => line.status == BankLineStatus.setAside
      ? line.copyWith(status: BankLineStatus.open, end: (payout: null, setAside: null))
      : line;

  /// Refuses a note longer than the server keeps.
  void _requireShort(String note) {
    if (note.length > 300) demoBankRefuse(DkCode.dkb02, 'a note has at most 300 characters');
  }

  /// Refuses a movement of a period of the books that is closed.
  void _requireOpenBooks(StoredBankLine line) {
    if (demoBooksClosedOn(line.valueDate, booksClosedThrough)) {
      demoBankRefuse(DkCode.dkb08, 'this movement is dated inside a closed period of the books');
    }
  }

  /// What an entry of [line] takes: [feeCents], or all that is left of the movement.
  int _amountToBook(StoredBankLine line, int? feeCents) {
    if (feeCents == null) {
      final left = line.isMoneyIn ? leftOnLine(line) : line.leftCents;
      if (left <= 0 || line.isRefund) demoBankRefuse(DkCode.dkb01, 'nothing is left of this movement');
      return left;
    }
    if (!line.isMoneyIn) demoBankRefuse(DkCode.dkb02, 'the bank keeps a fee of money in only');
    if (feeCents <= 0 || line.booked.feeCents + feeCents > line.amountCents) {
      demoBankRefuse(DkCode.dkb02, 'the fee is more than nothing and at most what the movement brought');
    }
    return feeCents;
  }

  @override
  Future<BankLineStatus?> bookLine(
    String lineId, {
    required String note,
    required String requestId,
    String? categoryId,
    String? vatRateId,
    int? feeCents,
  }) async {
    final line = _mine(lineId);
    final said = note.trim();
    final content = 'book $lineId $categoryId $vatRateId $feeCents $said';
    if (_done(requestId, content) case final status?) return status;
    _requireShort(said);
    _requireBookable(line);
    final amount = _amountToBook(line, feeCents);
    _requireOpenBooks(line);
    final isCost = feeCents != null || !line.isMoneyIn;
    ExpenseCategory? category;
    DemoEntryRate? rate;
    if (isCost) {
      category = (await entryCategories()).where((c) => c.id == categoryId && !c.retired).firstOrNull;
      if (category == null) demoBankRefuse(DkCode.dkx01, 'expense_category_unknown');
      rate = vatRateId == null ? null : (await entryRates()).where((r) => r.id == vatRateId).firstOrNull;
      if (vatRateId != null && rate == null) demoBankRefuse(DkCode.dkv02, 'this rate is not in use');
      final costs = line.booked.entries
          .where((e) => e.kind == BankEntryKind.cost || e.kind == BankEntryKind.fee)
          .fold<int>(0, (sum, e) => sum + e.amountCents);
      await requireCostAlone(costs + amount);
    } else {
      if (vatRateId != null) demoBankRefuse(DkCode.dkb02, 'an income with VAT needs an invoice');
      if (categoryId != null) demoBankRefuse(DkCode.dkb02, 'an income names no category of costs');
    }
    final split = rate == null ? null : vatInputSplit(amount, rate.percent, rate.deductiblePct);
    final entry = BankLineEntry(
      id: newId('entry'),
      kind: feeCents != null ? BankEntryKind.fee : (isCost ? BankEntryKind.cost : BankEntryKind.income),
      amountCents: amount,
      day: line.valueDate,
      categoryId: category?.id,
      categoryCode: category?.code ?? '',
      category: category?.filedText ?? '',
      vatPercent: rate?.percent,
      taxCents: split == null ? 0 : amount - split.netCents,
      note: said,
      by: customerName(actingMemberId()),
    );
    _post(line, entry, split?.deductibleCents ?? 0);
    changeLine(lineId, (l) => l.copyWith(booked: l.booked.plus(entry)));
    return _answer(requestId, content, lineId);
  }

  @override
  Future<BankLineStatus?> bookOwnMoney(String lineId, {required String note, required String requestId}) async {
    final asked = _mine(lineId);
    final said = note.trim();
    final content = 'own $lineId $said';
    if (_done(requestId, content) case final status?) return status;
    _requireShort(said);
    _requireBookable(asked, ownMoney: true);
    final line = _asOpen(asked);
    final amount = _amountToBook(line, null);
    _requireOpenBooks(line);
    final entry = BankLineEntry(
      id: newId('entry'),
      kind: BankEntryKind.own,
      amountCents: amount,
      day: line.valueDate,
      note: said,
      by: customerName(actingMemberId()),
    );
    _post(line, entry, 0);
    changeLine(lineId, (l) => _asOpen(l).copyWith(booked: l.booked.plus(entry)));
    return _answer(requestId, content, lineId);
  }

  @override
  Future<BankOwnAccount> fetchOwnMoneyAccount(String lineId) async {
    final line = allLines.where((l) => l.id == lineId).firstOrNull;
    if (line == null) demoBankRefuse(DkCode.dkn01, 'you may not do this for the bank statements');
    return ownMoneyAccount(isMoneyIn: line.isMoneyIn, day: line.valueDate);
  }

  /// Books what [lineId] is under [category], as a Demo space holds it from its start.
  void seedCost(String lineId, ExpenseCategory category) {
    final line = lineOf(lineId);
    final entry = BankLineEntry(
      id: newId('entry'),
      kind: BankEntryKind.cost,
      amountCents: line.leftCents,
      day: line.valueDate,
      categoryId: category.id,
      categoryCode: category.code,
      category: category.filedText,
      by: customerName(actingMemberId()),
    );
    _post(line, entry, 0);
    changeLine(lineId, (l) => l.copyWith(booked: l.booked.plus(entry)));
    refreshParts(lineId);
  }

  /// Writes [entry] of [line] in the books, or its reverse as the entry [undoneBy].
  void _post(StoredBankLine line, BankLineEntry entry, int deductibleCents, {String? undoneBy}) =>
      money.bankEntries.add((
        id: undoneBy ?? entry.id,
        undoesId: undoneBy == null ? null : entry.id,
        isIncome: entry.kind == BankEntryKind.income,
        ownMoneyIn: entry.kind == BankEntryKind.own ? line.isMoneyIn : null,
        isBankCharge: entry.categoryCode == BuiltInExpenseCategory.bankCharges,
        day: entry.day,
        amountCents: entry.amountCents,
        deductibleCents: deductibleCents,
        vatPercent: entry.vatPercent,
        currency: line.currency,
        reference: line.reference,
      ));

  /// Where [lineId] stands after its entries changed, kept as the answer of [requestId].
  BankLineStatus _answer(String requestId, String content, String lineId) {
    if (!lineOf(lineId).isMoneyIn) refreshParts(lineId);
    final status = lineOf(lineId).status;
    entryRequests[requestId] = (content: content, status: status);
    return status;
  }

  @override
  Future<BankLineStatus?> unbookLine(
    String lineId, {
    required String reason,
    required String requestId,
    String? entryId,
  }) async {
    final line = _mine(lineId);
    final why = reason.trim();
    final content = 'unbook $lineId $entryId $why';
    if (_done(requestId, content) case final status?) return status;
    if (why.isEmpty) demoBankRefuse(DkCode.dkb02, 'state why the entry is undone');
    if (why.length > 300) demoBankRefuse(DkCode.dkb02, 'the reason is longer than 300 characters');
    final named = [for (final e in line.booked.entries) if (entryId == null || e.id == entryId) e];
    if (named.isEmpty) demoBankRefuse(DkCode.dkb01, 'this movement carries no such entry');
    if (named.length > 1) {
      demoBankRefuse(DkCode.dkb02, 'this movement carries several entries: name the one to undo');
    }
    final entry = named.single;
    if (entry.kind == BankEntryKind.fee && leftOnLine(line) < entry.amountCents) {
      demoBankRefuse(DkCode.dkb04, 'the payments or the income of this movement need this fee: undo one of them first');
    }
    if (demoBooksClosedOn(entry.day, booksClosedThrough)) {
      demoBankRefuse(DkCode.dkb06, 'this entry is dated inside a closed period of the books');
    }
    final BankEntryToPost posted = money.bankEntries.firstWhere((e) => e.id == entry.id);
    _post(line, entry, posted.deductibleCents, undoneBy: newId('entry'));
    changeLine(lineId, (l) => l.copyWith(booked: l.booked.without(entry.id)));
    return _answer(requestId, content, lineId);
  }

  @override
  Future<Map<String, BankLastTime>> fetchLastTime(String statementId) async {
    final retired = {for (final c in await entryCategories()) if (c.retired) c.id};
    final ended = [for (final l in allLines) if (_endOf(l) case final end?) (line: l, end: end)]
      ..sort((a, b) => b.line.valueDate.compareTo(a.line.valueDate));
    final last = <String, BankLastTime>{};
    for (final l in allLines) {
      final carries = l.booked.entries.isNotEmpty ||
          l.payments.isNotEmpty ||
          l.supplierMoney.refunds.isNotEmpty ||
          l.tillMoney.carries;
      if (l.status != BankLineStatus.open || carries || statementOf(l.id) != statementId) continue;
      final alike = ended.where((e) => e.line.isMoneyIn == l.isMoneyIn);
      final iban = l.counterpartyIban;
      final account = alike.where((e) => iban.isNotEmpty && e.line.counterpartyIban == iban);
      final key = _keyOf(l);
      final text = alike.where((e) => key.isNotEmpty && _keyOf(e.line) == key);
      final found = account.firstOrNull ?? text.firstOrNull;
      if (found == null) continue;
      final (:entry, :aside) = found.end;
      last[l.id] = BankLastTime(
        lineId: l.id,
        reason: account.isEmpty ? BankLastReason.text : BankLastReason.iban,
        day: found.line.valueDate,
        kind: entry?.kind,
        setAside: aside,
        categoryId: retired.contains(entry?.categoryId) ? null : entry?.categoryId,
        categoryCode: entry?.categoryCode ?? '',
        category: entry?.category ?? '',
      );
    }
    return last;
  }

  /// What [line] ended as without a bill or an invoice: its cost, income or own money, or the kind it was set aside as.
  ({BankLineEntry? entry, BankSetAsideKind? aside})? _endOf(StoredBankLine line) {
    final entry = line.booked.entries.where((e) => e.kind != BankEntryKind.fee).lastOrNull;
    if (entry != null) return (entry: entry, aside: null);
    final aside = line.status == BankLineStatus.setAside ? line.setAside?.kind : null;
    return aside == null || aside == BankSetAsideKind.returned ? null : (entry: null, aside: aside);
  }

  /// The text two movements are compared by.
  String _keyOf(StoredBankLine l) => bankTextKey('${l.counterpartyName} ${l.remittance}');
}
