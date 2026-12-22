// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../features/money/domain/bank/bank_records.dart';
import '../../../features/money/domain/bank/bank_statement.dart';
import 'bank_accounts_and_returns.dart';
import 'bank_line_ends.dart';
import 'bank_statement_demo_seed.dart' show DemoBankLinePairs;
import 'bank_unmatch_in.dart';
import 'demo_money.dart';

// #4496 -- the Demo's bank accounts are seeded with its statements.
export 'bank_accounts_and_returns.dart' show FakeBankAccountRepository, demoBankAccountsOf;

/// The bank statements in memory, with the server's rules the screens
/// show (import_bank_statement_v1 and the line decisions of #2380): the
/// same file imports nothing twice, a bank id already known for the
/// account is not created again, a movement without one that resembles
/// another statement's waits for a review, money in becomes one payment of
/// the invoice's member and is matched through the demo's own match, money
/// out reconciles a reported payment, and that reconciliation is undone
/// once, with a reason, giving the payment back to the candidates.
class FakeBankStatementRepository
    with DemoBankLineParts, DemoBankLineEnds, DemoBankLineCloses, DemoBankLineLinks, DemoBankLinePairs,
        DemoBankLineReturns, DemoBankLineExpected
    implements BankStatementRepository {
  FakeBankStatementRepository({required this.money, required this.today});

  @override
  final DemoMoney money;
  @override
  final DateTime today;

  /// The payments reported as made and not yet reconciled: what a movement
  /// out of the same amount and currency may reconcile.
  final reportedPayments = <DemoReportedPayment>[];
  final statements = <StoredBankStatement>[];
  final _lines = <String, List<StoredBankLine>>{};
  final _sources = <String, String>{};
  @override
  final paymentsByLine = <String, String>{};
  var _next = 1;

  @override
  String newId(String kind) => 'demo-$kind-${_next++}';

  /// The financial fields of a movement, without the account's name (0987's movement_hash).
  static String _hash(BankLine l) => sha256
      .convert(
        utf8.encode(
          [
            l.bookingDate.toIso8601String(),
            l.valueDate.toIso8601String(),
            l.amountCents,
            l.currency,
            l.reference,
            l.endToEndId,
            l.counterpartyIban,
            l.remittance,
          ].join('|'),
        ),
      )
      .toString();

  @override
  Future<List<StoredBankStatement>> fetchStatements(String workspaceId) async => [
    for (final s in statements)
      StoredBankStatement(
        id: s.id,
        format: s.format,
        account: s.account,
        currency: s.currency,
        from: s.from,
        to: s.to,
        lineCount: _lines[s.id]!.length,
        openCount: _lines[s.id]!.where((l) => l.status.isOpen).length,
        statementRef: s.statementRef,
        fileName: s.fileName,
        sourceSha256: s.sourceSha256,
        openingCents: s.openingCents,
        closingCents: s.closingCents,
      ),
  ]..sort((a, b) => b.to.compareTo(a.to));

  @override
  Future<List<StoredBankLine>> fetchLines(String statementId) async => [
    // #5201, #5285, #5286, #5203
    for (final l in (_lines[statementId] ?? const <StoredBankLine>[])
        .map(withLineBill)
        .map(withPairCandidates)
        .map(withReturnCandidates)
        .map(withExpectedCandidates)
        .map((l) => demoWithAllocations(money, l, paymentsByLine[l.id] ?? l.declaredPayment?.id)))
      if (l.status != BankLineStatus.open)
        l
      else if (l.isMoneyIn)
        // #5136 L6, BK1 (#5213)
        l.copyWith(payoutCandidates: payoutCandidatesOf(l, allLines), declaredCandidates: declaredCandidatesOf(l))
      else
        // BK1 (#5204) -- a refund only for a movement that carries nothing yet.
        _withCandidates(l).copyWith(refundCandidates: l.payments.isEmpty ? refundCandidatesOf(l) : const []),
  ];

  @override
  Iterable<StoredBankLine> get allLines => _lines.values.expand((l) => l);

  /// #5202 -- the payments up to what is left of [l], and every open bill of its currency.
  StoredBankLine _withCandidates(StoredBankLine l) => l.copyWith(
    outgoingCandidates: [
      for (final r in [...reportedPayments, ...unlinkedBillPayments])
        if (r.currency == l.currency && r.payment.amountCents <= l.leftCents)
          r.payment,
    ],
    billCandidates: [...?bills?.openBills(l.currency)],
  );

  /// #2380 — the originals kept, by workspace and digest.
  final originals = <String, Uint8List>{};

  /// How many times an original was stored (tests: once per file).
  int originalWrites = 0;

  @override
  Future<void> storeOriginal(
    String workspaceId, {
    required String sourceSha256,
    required List<int> bytes,
  }) async {
    originalWrites++;
    originals.putIfAbsent(
        '$workspaceId/$sourceSha256', () => Uint8List.fromList(bytes));
  }

  @override
  Future<Uint8List> fetchOriginal(
    String workspaceId,
    String sourceSha256,
  ) async {
    final bytes = originals['$workspaceId/$sourceSha256'];
    if (bytes == null) throw StateError('no original $sourceSha256');
    return bytes;
  }

  @override
  Future<BankImportResult> importStatement(
    String workspaceId, {
    required BankStatement statement,
    required String sourceSha256,
    required String fileName,
    String? bankAccountId,
  }) async => _import(statement, sourceSha256, fileName, bankAccountId);

  /// Seeds a deterministic statement in the in-memory Demo only.
  BankImportResult seedStatement(BankStatement statement, String digest, String fileName) =>
      _import(statement, digest, fileName);

  /// #4496 -- the account a statement is of: the one picked, else the one its name is a key of.
  final _accountOf = <String, String>{};

  /// #5285 -- the names of the Demo's accounts, by the account a statement was imported into.
  final accountNames = <String, String>{};

  @override
  ({String scope, String name}) accountOfLine(String lineId) {
    final statement = statementOf(lineId);
    final scope = _accountOf[statement] ?? statement;
    return (scope: scope, name: accountNames[scope] ?? statements.firstWhere((s) => s.id == statement).account);
  }

  BankImportResult _import(
    BankStatement statement,
    String sourceSha256,
    String fileName, [
    String? bankAccountId,
  ]) {
    final scope = bankAccountId ?? 'name:${bankAccountKey(statement.account)}';
    final known = _sources[sourceSha256];
    if (known != null) {
      return BankImportResult(
        statementId: known,
        repeated: true,
        created: 0,
        known: statement.lines.length,
        review: 0,
      );
    }
    final id = newId('statement');
    final existing = [
      for (final s in statements)
        if (_accountOf[s.id] == scope) ...?_lines[s.id],
    ];
    final ids = {
      for (final l in existing)
        if (l.transactionId.isNotEmpty) l.transactionId,
    };
    final hashes = {for (final l in existing) ?_hashes[l.id]};
    final stored = <StoredBankLine>[];
    var skipped = 0, review = 0;
    for (final l in statement.lines) {
      if (l.transactionId.isNotEmpty && !ids.add(l.transactionId)) {
        skipped++;
        continue;
      }
      final hash = _hash(l);
      final resembles = l.transactionId.isEmpty && hashes.contains(hash);
      if (resembles) review++;
      final line = _stored(
        l,
        newId('line'),
        resembles ? BankLineStatus.review : BankLineStatus.open,
      );
      _hashes[line.id] = hash;
      stored.add(line);
    }
    _sources[sourceSha256] = id;
    _lines[id] = stored;
    _accountOf[id] = scope;
    statements.add(
      StoredBankStatement(
        id: id,
        format: statement.format,
        account: statement.account,
        currency: statement.currency,
        from: statement.from,
        to: statement.to,
        lineCount: stored.length,
        openCount: stored.length,
        statementRef: statement.statementId,
        fileName: fileName,
        sourceSha256: sourceSha256,
        openingCents: statement.openingCents,
        closingCents: statement.closingCents,
      ),
    );
    return BankImportResult(
      statementId: id,
      repeated: false,
      created: stored.length - review,
      known: skipped,
      review: review,
    );
  }

  final _hashes = <String, String>{};

  static StoredBankLine _stored(BankLine l, String id, BankLineStatus status) =>
      StoredBankLine(
        id: id,
        position: l.position,
        bookingDate: l.bookingDate,
        valueDate: l.valueDate,
        amountCents: l.amountCents,
        currency: l.currency,
        status: status,
        transactionId: l.transactionId,
        counterpartyName: l.counterpartyName,
        counterpartyIban: l.counterpartyIban,
        reference: l.reference,
        endToEndId: l.endToEndId,
        remittance: l.remittance,
        kind: l.kind,
      );

  (String, int) _find(String lineId) {
    for (final e in _lines.entries) {
      final i = e.value.indexWhere((l) => l.id == lineId);
      if (i >= 0) return (e.key, i);
    }
    throw StateError('unknown bank line');
  }

  @override
  BankLineStatus setLine(
    String lineId,
    BankLineStatus status, {
    ({String? id, String? number})? invoice,
    ({String? memberId})? payment,
    bool? billPayment,
    ({PayoutCandidate? payout, BankSetAside? setAside})? end,
  }) {
    final (statement, i) = _find(lineId);
    final memberId = payment?.memberId;
    _lines[statement]![i] = _lines[statement]![i].copyWith(
      status: status,
      invoiceId: invoice?.id,
      invoiceNumber: invoice?.number,
      clearInvoice: invoice != null && invoice.id == null,
      paymentMemberId: memberId,
      paymentMemberName: memberId == null ? null : memberName(memberId),
      clearPayment: payment != null && memberId == null,
      billPayment: billPayment,
      outgoingCandidates: const [],
      billCandidates: const [],
      end: end,
    );
    return status;
  }

  @override
  BankLineStatus changeLine(String lineId, StoredBankLine Function(StoredBankLine line) change) {
    final (statement, i) = _find(lineId);
    final changed = change(_lines[statement]![i]);
    _lines[statement]![i] = changed;
    return changed.status;
  }

  @override
  String statementOf(String lineId) => _find(lineId).$1;

  @override
  StoredBankLine lineOf(String lineId) {
    final (statement, i) = _find(lineId);
    return _lines[statement]![i];
  }

  @override
  Future<BankLineStatus?> matchLine(
    String lineId, {
    required String invoiceId,
    required MatchResolution resolution,
    required String note,
  }) async {
    final line = lineOf(lineId);
    if (!mayMatch(lineId)) {
      throw StateError('this movement already settles an invoice');
    }
    if (line.status == BankLineStatus.review) {
      throw StateError('review this movement first');
    }
    if (!line.isMoneyIn || line.status == BankLineStatus.duplicate) {
      throw StateError('this movement settles no invoice');
    }
    if (line.status == BankLineStatus.matched ||
        line.status == BankLineStatus.pending) {
      throw StateError('this movement already settles an invoice');
    }
    final invoice = money.invoices.firstWhere(
      (i) => i.id == invoiceId,
      orElse: () => throw StateError('unknown invoice'),
    );
    if (invoice.currency != line.currency) {
      throw StateError('the invoice is in another currency');
    }
    final payment = paymentsByLine.putIfAbsent(lineId, () {
      final id = newId('payment');
      money.ledger.add(
        LedgerEntry(
          id: id,
          memberId: invoice.memberId,
          kind: LedgerKind.credit,
          category: LedgerCategory.payment,
          amountCents: line.amountCents,
          description: line.reference.isNotEmpty ? line.reference : line.remittance,
          period: yearMonth(line.valueDate.year, line.valueDate.month),
          createdAt: today,
          occurredOn: line.valueDate,
        ),
      );
      return id;
    });
    final before = money.invoiceMatchesStore[invoiceId];
    await money.invoiceCommands.matchInvoice(
      invoiceId: invoiceId,
      paymentLedgerId: payment,
      resolution: resolution,
      note: note,
    );
    demoRecordMatchPayment(money, invoiceId, before);
    final pending = money.invoiceMatchesStore[invoiceId]?.pending ?? false;
    // As `bank_line_status`: pending while a part waits, matched once the
    // parts add up to the line, recorded while part of it is still free.
    final used = money.usedPaymentCents[payment] ?? 0;
    return setLine(
      lineId,
      pending
          ? BankLineStatus.pending
          : used >= line.amountCents
          ? BankLineStatus.matched
          : BankLineStatus.recorded,
      invoice: (id: invoiceId, number: invoice.number),
    );
  }

  @override
  Future<BankLineStatus?> reviewLine(
    String lineId, {
    required bool duplicate,
  }) async {
    if (lineOf(lineId).status != BankLineStatus.review) {
      throw StateError('this movement is not waiting for a review');
    }
    return setLine(
      lineId,
      duplicate ? BankLineStatus.duplicate : BankLineStatus.open,
    );
  }

  @override
  Future<BankLineStatus?> reconcileOut(
    String lineId, {
    required String outgoingPaymentId,
  }) async {
    final line = _withCandidates(lineOf(lineId));
    if (line.isMoneyIn || line.status != BankLineStatus.open) {
      throw StateError('only open money out reconciles a payment');
    }
    if (!line.outgoingCandidates.any((c) => c.id == outgoingPaymentId)) {
      throw StateError('unknown outgoing payment');
    }
    // #5202 -- from either list a movement out may take it from.
    final isReported = reportedPayments.any((r) => r.payment.id == outgoingPaymentId);
    final from = isReported ? reportedPayments : unlinkedBillPayments;
    final reported = from.firstWhere((r) => r.payment.id == outgoingPaymentId);
    from.remove(reported);
    final p = reported.payment;
    return mapPart(
      lineId,
      BankLinePayment(id: p.id, amountCents: p.amountCents, payee: p.payee, reference: p.reference),
      reported: reported,
    );
  }

  /// The reconciliations undone, as the server records them: the line, the
  /// payment let go and why, by request id.
  @override
  final unreconciliations =
      <String, ({String lineId, String paymentId, String reason})>{};

  @override
  Future<BankLineStatus?> unreconcileOut(
    String lineId, {
    required String reason,
    required String requestId,
    String? paymentId,
  }) async {
    final done = unreconciliations[requestId];
    if (done != null) {
      if (done.lineId != lineId) {
        throw StateError(
          'this request id was already used for a different request',
        );
      }
      return lineOf(lineId).status;
    }
    if (reason.trim().isEmpty) {
      throw StateError('state why the reconciliation is undone');
    }
    // #5202 -- the payment named, or the line's only one.
    final part = takePart(lineId, paymentId);
    final reported = part.reported;
    if (reported == null) {
      unlinkBill(lineId, part, requestId, reason.trim()); // the bill stays paid
    } else {
      reportedPayments.add(reported);
      unreconciliations[requestId] = (lineId: lineId, paymentId: reported.payment.id, reason: reason.trim());
    }
    return dropPart(lineId, part);
  }

  final unmatches = <String, DemoUnmatch>{}; // #2380, by request id
  DateTime? booksClosedThrough; // #2380, the last day the books are closed
  String Function() actingMemberId = () => 'member-1'; // the active persona
  @override
  bool Function() mayUnmatch = () => true; // issueInvoices

  /// #4053 — whether [lineId] may be matched now: another hand may have
  /// settled it since the list was read.
  bool Function(String lineId) mayMatch = (_) => true;

  @override
  Future<BankLineStatus?> unmatchIn(
    String lineId, {
    required String reason,
    required String requestId,
  }) async {
    final why = reason.trim();
    demoRequireIssueRight(allowed: mayUnmatch());
    if (demoUnmatchIsReplay(unmatches, requestId, lineId, why)) {
      return lineOf(lineId).status;
    }
    if (lineOf(lineId).isCustomerPayment) return takeBack(lineId, why, requestId); // #5136 L3
    if (lineOf(lineId).declaredPayment != null || unlinks.containsKey(requestId)) {
      return detach(lineId, why, requestId); // BK1 (#5213)
    }
    final target = demoUnmatchTarget(money: money, line: lineOf(lineId),
        paymentId: paymentsByLine[lineId], closedThrough: booksClosedThrough);
    demoApplyUnmatch(money, target, actingMemberId(), today, reason: why);
    unmatches[requestId] = (lineId: lineId, invoiceId: target.invoice.id,
        paymentId: target.payment.id, reason: why);
    return setLine(lineId, BankLineStatus.recorded, invoice: (id: null, number: null));
  }
}
