// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/command_receipt.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/money/domain/invoice_commands.dart';
import 'package:deskilo/features/money/domain/invoicing_wizard.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../bank_unmatch_in.dart' show demoRecordMatchPayment;
import '../demo_answered_requests.dart';
import '../demo_money.dart';
import 'demo_invoice_payment.dart';
import 'demo_issuing.dart';
import 'demo_payment_apply.dart';
import 'demo_payment_day.dart';
import 'demo_waiting_match.dart';

/// #2591 — what a person does to an invoice, in the demo: answered from one
/// space's in-memory money store ([DemoMoney]); every other port of
/// that space reads and writes the same store.
class DemoInvoiceCommands implements InvoiceCommands {
  DemoInvoiceCommands(this._m);

  final DemoMoney _m;

  /// The business's currency (the workspace's, on the server): what this
  /// space issues invoices in and the only one a payment settles (#3671).
  String currency = 'EUR';

  /// Distinguishable snapshots for the archive filters, unless the session
  /// names its buyers: a test fake only, every Demo space names them (#3674,
  /// #4833: the fixture check refuses a space that does not).
  ({String name, String address}) _buyerOf(String memberId) =>
      _m.invoiceQueries.buyers.named(memberId) ??
      (
        name: memberId == 'member-1' ? 'Flo' : 'Ana',
        address: '1 Rue Test, 34120 Pézenas',
      );

  /// #3994 (0784) — a correction is of the kind of the invoice it
  /// replaces: sent as full it takes that kind, another kind is refused.
  InvoiceKind _correctionKind(String? replacesId, InvoiceKind kind) {
    final replaced = _m.invoices.where((i) => i.id == replacesId).firstOrNull;
    final own = replaced?.kind.correctionKind ?? InvoiceKind.full;
    if (own == InvoiceKind.full || kind == own) return kind;
    if (kind == InvoiceKind.full) return own;
    throw const PostgrestException(
      message: 'a correction is of the kind of the invoice it replaces',
      code: DkCode.dki08,
    );
  }

  /// The lines of the month that an invoice of [kind] names; none: there is nothing to invoice.
  /// A [correction] states them as they are; for a new invoice credits alone are nothing, as on the server.
  List<InvoiceLine> monthLines(String memberId, String period, InvoiceKind kind, {bool correction = false}) {
    final month = _m.derivedLines(memberId, period);
    return correction
        ? [for (final l in month) if (lineBelongsTo(l, kind)) l]
        : billPartOf((lines: month, totalCents: 0), kind).lines;
  }

  /// Refuses a month that may not be written for [memberId], as the server does; a test fake without members takes anybody.
  void _requireBillable(String memberId, String period, InvoiceKind kind) {
    if (!(_m.accountQueries.statementSource?.months.billableIn(memberId, period, kind) ?? true)) {
      throw const PostgrestException(message: 'unknown subject member', code: DkCode.dkn04);
    }
  }

  @override
  Future<String> createInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
    String? replacesId,
    bool detailed = false,
    InvoiceKind kind = InvoiceKind.full,
    String buyerReference = '',
    String purchaseOrder = '',
    String correctionReason = '',
  }) async {
    kind = _correctionKind(replacesId, kind); // #3994 (0784)
    _m.lastCorrectionReason = correctionReason;
    _m.lastBuyerReference = buyerReference;
    _m.lastPurchaseOrder = purchaseOrder;
    _requireBillable(memberId, period, kind);
    // Server contract (0067/0142): one ACTIVE invoice per member, month and KIND; a full one blocks both.
    if (_m.invoices.any(
      (i) =>
          i.memberId == memberId &&
          i.period == period &&
          !i.isVoided &&
          i.id != replacesId &&
          (i.kind == kind ||
              i.kind == InvoiceKind.full ||
              kind == InvoiceKind.full),
    )) {
      throw const PostgrestException(message: 'period already invoiced for this member', code: DkCode.dki07);
    }
    // #827 — the kind narrows the lines the way invoice_lines_for does.
    final lines = demoTaxedLines(_m, monthLines(memberId, period, kind, correction: replacesId != null)); // #4833 at the space's rate in force
    if (lines.isEmpty) throw StateError('nothing to invoice for this period');
    var replacesNumber = '';
    if (replacesId != null) {
      // Server contract (0061): the reference must resolve, one direct
      // replacement per invoice, and the replaced one ends up voided in
      // the same transaction.
      final i = _m.invoices.indexWhere((inv) => inv.id == replacesId);
      if (i < 0) throw StateError('unknown invoice');
      if (_m.invoices.any((inv) => inv.replacesInvoiceId == replacesId)) {
        throw const PostgrestException(message: 'invoice already replaced', code: DkCode.dki05);
      }
      if (!_m.invoices[i].isVoided) {
        _m.invoices[i] = _m.invoices[i].copyWith(voidedAt: _m.clock(), voidedByName: demoActorOf(_m));
      }
      replacesNumber = _m.invoices[i].number;
    }
    // #3292 / #4880 — numbered by the space's one series and dated by its
    // clock, exactly as the numbering preview reads them.
    final (buyer, seller) = (_buyerOf(memberId), demoIssuerOf(_m)); // #4833 the space's own row, who acts
    final total = lines.fold(0, (sum, l) => sum + l.amountCents);
    final invoice = Invoice(
      id: 'inv-${_m.nextInvoiceId++}',
      workspaceId: workspaceId,
      memberId: memberId,
      number: demoDrawNumber(_m, demoInvoiceJournal(_m, credit: total < 0)),
      issuedAt: _m.clock(),
      dueOn: demoDueOn(_m.clock()), // #4051 frozen at issue, as invoice_maturity_freeze does
      legalSnapshot: _m.standaloneInvoiceCommands.frozenFacts(workspaceId, memberId),
      period: period, title: period,
      lines: lines,
      totalCents: total,
      currency: currency,
      memberName: buyer.name,
      memberAddress: buyer.address,
      workspaceName: seller.name,
      workspaceAddress: seller.address,
      issuerName: demoIssuedBy(_m, buyer: buyer.name),
      signature: 'f' * 64, vatTotals: demoGrossVatTotals(lines), // #4833 frozen as the server does
      replacesInvoiceId: replacesId,
      replacesNumber: replacesNumber,
      detailed: detailed,
      kind: kind, keepsOriginal: true, // #3853 kept from issue, as on the server
      detailLedger: detailed
          ? [
              for (final entry in _m.ledger)
                if (entry.memberId == memberId && entry.period == period)
                  InvoiceDetailEntry(
                    on: entry.createdAt.toIso8601String().split('T').first,
                    category: entry.category.name,
                    label: entry.description,
                    amountCents: entry.kind == LedgerKind.credit ? -entry.amountCents : entry.amountCents,
                  ),
            ]
          : const [],
      attendance: detailed ? List.of(_m.attendanceSeed) : const [],
    );
    _m.invoices.insert(0, invoice);
    return invoice.id;
  }

  @override
  Future<String> issueInvoiceWithReceipt(InvoiceIssueCommand c) async {
    final receipts = _m.invoiceReceipts;
    final key = '${c.workspaceId}|${c.requestId}';
    final known = receipts[key];
    if (known != null) return known;
    final id = await createInvoice(
      workspaceId: c.workspaceId,
      memberId: c.memberId,
      period: c.period,
      detailed: c.detailed,
      kind: c.kind,
      buyerReference: c.buyerReference,
      purchaseOrder: c.purchaseOrder,
      correctionReason: c.correctionReason,
    );
    return receipts[key] = id;
  }

  /// What the Demo's command under a request id does to the invoice.
  Future<void> voidInvoice(String invoiceId) async {
    final i = _m.invoices.indexWhere((inv) => inv.id == invoiceId);
    if (i < 0) throw StateError('unknown invoice');
    if (_m.invoices[i].isVoided) throw const PostgrestException(message: 'invoice already voided', code: DkCode.dki03);
    // a deposit an invoice takes off stays, and so does the credit note a deposit rests on
    final deposits = _m.standaloneInvoiceCommands.deposits;
    if (deposits.deductedBy(invoiceId) ?? deposits.keptBy(_m.invoices[i]) case final number?) {
      throw PostgrestException(
        message: 'an invoice takes this deposit off',
        code: DkCode.dki04,
        details: jsonEncode({'reason': 'deposit_deducted', 'number': number}),
      );
    }
    // 0068 — a paid invoice is definitive.
    if (_m.invoiceMatchesStore.containsKey(invoiceId)) {
      throw const PostgrestException(message: 'invoice is matched', code: DkCode.dki04);
    }
    // #4558 (1043) -- an invoice its credit notes correct is never also marked erroneous.
    if (_m.invoices.any((c) => c.creditOfInvoiceId == invoiceId && !c.isVoided)) {
      throw const PostgrestException(message: 'invoice is credited', code: DkCode.dki04, details: '{"reason": "credited"}');
    }
    _m.invoices[i] = _m.invoices[i].copyWith(
      voidedAt: _m.clock(),
      voidedByName: demoActorOf(_m),
    );
    // the invoices a collective invoice took stand for themselves again
    for (final (at, invoice) in _m.invoices.indexed) {
      if (invoice.settledByInvoiceId == invoiceId) _m.invoices[at] = invoice.copyWith(settledByInvoiceId: null);
    }
  }

  @override
  Future<void> remindInvoice(String invoiceId, {required String requestId}) async {
    if (_reminded.answerTo(requestId, invoiceId) != null) return;
    final invoice = _m.invoices.where((i) => i.id == invoiceId).firstOrNull;
    if (invoice == null) throw StateError('unknown invoice');
    if (invoice.isVoided) throw const PostgrestException(message: 'invoice is voided', code: DkCode.dki03);
    // #1913 — the server refuses a held invoice; so does the demo.
    if (_m.dunningHolds.containsKey(invoiceId)) {
      throw StateError('this invoice is on hold');
    }
    final match = _m.invoiceMatchesStore[invoiceId];
    final due = invoiceBalanceOf(invoice, match, all: _m.invoices, matches: _m.invoiceMatchesStore).remainingCents;
    // any payment that waits holds the whole reminder, a further part as much as the first
    if (due <= 0 || demoInvoiceBalance(_m, invoice).waiting > 0) {
      throw StateError('no collectible balance');
    }
    final history = _m.invoiceReminders.putIfAbsent(invoiceId, () => []);
    _m.reminderAmounts[(invoiceId, history.length)] = (cents: due, currency: invoice.currency);
    history.add(_m.clock());
    _reminded.keep(requestId, invoiceId, invoiceId);
  }

  /// The reminders recorded, by the request of each.
  final _reminded = DemoAnsweredRequests<String>();

  @override
  Future<String> settleInvoices({
    required String workspaceId,
    required String memberId,
    required List<String> invoiceIds,
    String note = '',
  }) async {
    if (invoiceIds.length < 2) {
      throw StateError('settle at least two invoices');
    }
    _m.settlements.add((memberId: memberId, invoiceIds: invoiceIds));
    // #831 — build the document the server builds: the sources' lines
    // tagged with their number, the snapshot, the back-pointers.
    final sources = [
      for (final id in invoiceIds) ..._m.invoices.where((i) => i.id == id),
    ];
    // Older tests settle ids the fake never issued: they only observe
    // the call, so build nothing for them.
    if (sources.length != invoiceIds.length) return _m.nextSettlementId;
    final settlementId = 'inv-settle-${_m.settlements.length}';
    final settlement = Invoice(
      id: settlementId,
      workspaceId: workspaceId,
      memberId: memberId,
      number: _m.nextSettlementId,
      issuedAt: _m.clock(),
      title: _m.nextSettlementId,
      lines: [
        for (final s in sources)
          for (final l in s.lines) l.copyWith(sourceNumber: s.number),
      ],
      totalCents: sources.fold(0, (t, s) => t + s.totalCents),
      currency: sources.first.currency,
      memberName: sources.first.memberName,
      memberAddress: sources.first.memberAddress,
      workspaceName: sources.first.workspaceName,
      workspaceAddress: sources.first.workspaceAddress,
      issuerName: demoActorOf(_m),
      signature: 's' * 64,
      kind: InvoiceKind.settlement,
      settles: [
        for (final s in sources)
          SettledSource(
            invoiceId: s.id,
            number: s.number,
            period: s.period,
            kind: s.kind,
            totalCents: s.totalCents,
            lines: s.lines,
          ),
      ],
    );
    for (var i = 0; i < _m.invoices.length; i++) {
      if (invoiceIds.contains(_m.invoices[i].id)) {
        _m.invoices[i] = _m.invoices[i].copyWith(
          settledByInvoiceId: settlementId,
        );
      }
    }
    _m.invoices.insert(0, settlement);
    demoAskForSettlement(_m, settlement);
    // The server returns the new document's id; the sheet looks its
    // number up from there (#831).
    return settlementId;
  }

  /// #3671 — the part [payment] settles on [invoiceId], as the server says
  /// it: a payment may settle several invoices and is taken again while
  /// something is left of it, never by the invoice that already holds a part;
  /// without an amount the part is what is left.
  int _partOf(
    LedgerEntry payment, {
    required String invoiceId,
    required String? latest,
    required int? amountCents,
  }) {
    final left = _m.remainingOf(payment);
    final holdsPart =
        latest == payment.id ||
        (_m.invoiceMatchPaymentsStore[invoiceId] ?? const []).any(
          (r) => r.paymentLedgerId == payment.id,
        );
    if (left <= 0 || holdsPart) throw StateError('payment already matched');
    if (amountCents != null && (amountCents <= 0 || amountCents > left)) {
      throw StateError('the amount is more than what is left of the payment');
    }
    return amountCents ?? left;
  }

  /// The resolution a payment of [paidCents] is recorded under on [invoice], which still owes [dueCents]: the one
  /// [sent], or a refusal in the server's words when the amount does not bear it out or it needs a note.
  MatchResolution _recordedAs(
    Invoice invoice,
    MatchResolution sent, {
    required int paidCents,
    required int dueCents,
    required bool noted,
  }) {
    if (dueCents <= 0) throw StateError('nothing is due on this invoice');
    // A page that leaves the credit notes out calls the payment that settles a credited invoice a part of it.
    if (sent == MatchResolution.underAccepted &&
        paidCents == dueCents &&
        _m.invoices.any((c) => c.creditOfInvoiceId == invoice.id && !c.isVoided)) {
      return MatchResolution.exact;
    }
    if (sent == MatchResolution.exact && paidCents != dueCents) {
      throw StateError('amount does not match the invoice');
    }
    if (sent.isOverpaid && paidCents <= dueCents) {
      throw StateError('amount does not exceed the invoice');
    }
    if (sent == MatchResolution.underAccepted && paidCents >= dueCents) {
      throw StateError('amount is not below the invoice');
    }
    if ((sent == MatchResolution.overForced || sent == MatchResolution.underAccepted) && !noted) {
      throw StateError('a note is required');
    }
    return sent;
  }

  @override
  Future<void> matchInvoice({
    required String invoiceId,
    required String paymentLedgerId,
    required MatchResolution resolution,
    String note = '',
    int? amountCents,
  }) async {
    final invoice = _m.invoices.where((i) => i.id == invoiceId).firstOrNull;
    if (invoice == null) throw StateError('unknown invoice');
    if (invoice.isVoided) throw const PostgrestException(message: 'invoice is voided', code: DkCode.dki03);
    // #506 — a STANDING partial accepts ADDITIONAL payments against the
    // remaining amount, and so does a settled invoice once a cancelled credit
    // note leaves something due; anything else refuses like before.
    final existing = _m.invoiceMatchesStore[invoiceId];
    final additional =
        existing != null &&
        !existing.pending &&
        existing.writeoffAt == null &&
        (existing.settles == MatchResolution.underAccepted || demoStillDue(_m, invoice) > 0);
    if (existing != null && !additional) {
      throw const PostgrestException(message: 'invoice already matched', code: DkCode.dki06);
    }
    // 0068 — the amount comes FROM the selected registered payment;
    // #512 — account credits (credit-note excess) settle too.
    final payment = _m.ledger
        .where(
          (entry) =>
              entry.id == paymentLedgerId &&
              entry.memberId == invoice.memberId &&
              entry.kind == LedgerKind.credit &&
              (entry.category == LedgerCategory.payment ||
                  entry.category == LedgerCategory.adjustment),
        )
        .firstOrNull;
    if (payment == null) throw StateError('unknown payment');
    demoRefuseWaitingCredit(_m, payment.id);
    // #512 — a credit baked into an issued invoice was spent there; one a person assigns is no line of any.
    if (payment.allocationMode == 'legacy' && _m.invoices.any(
      (i) =>
          i.memberId == invoice.memberId &&
          !i.isVoided &&
          i.period == payment.period &&
          i.issuedAt.isAfter(payment.createdAt),
    )) {
      throw StateError('credit already deducted on an issued invoice');
    }
    final paidCents = _partOf(
      payment,
      invoiceId: invoiceId,
      latest: existing?.paymentLedgerId,
      amountCents: amountCents,
    );
    // #506 — every amount rule compares against what is STILL DUE.
    final dueCents = demoStillDue(_m, invoice);
    final trimmed = note.trim();
    resolution = _recordedAs(invoice, resolution, paidCents: paidCents, dueCents: dueCents, noted: trimmed.isNotEmpty);
    if (resolution == MatchResolution.overCreditNote) {
      demoCreditTheRest(_m, invoice, payment, paidCents - dueCents, trimmed);
    }
    _m.usePayment(paymentLedgerId, paidCents);
    final eventId = demoAskForMatch(_m, invoice, paidCents, resolution);
    final counts = demoEnteredPaymentDay(_m, invoice, payment);
    final part = InvoiceMatch(
      invoiceId: invoiceId,
      paidCents: paidCents,
      resolution: resolution.wire,
      note: trimmed,
      status: (_m.matchPolicyConfigured ? MatchStatus.pending : MatchStatus.confirmed).wire,
      paymentLedgerId: paymentLedgerId,
      matchedAt: counts,
      byName: demoActorOf(_m),
      eventId: eventId,
    );
    if (additional) {
      if (part.pending) return demoAddWaitingPart(_m, existing, part);
      // #506 — the aggregate grows; full settlement flips the state.
      _m.invoiceMatchesStore[invoiceId] = InvoiceMatch(
        invoiceId: invoiceId,
        paidCents: existing.paidCents + paidCents,
        resolution: resolution.wire,
        note: trimmed.isEmpty ? existing.note : trimmed,
        paymentLedgerId: paymentLedgerId,
        matchedAt: demoLastPaymentDay(existing.matchedAt, counts),
        byName: demoActorOf(_m),
      );
      // The books and the tax return need each payment on its own day, not only their sum.
      demoRecordMatchPayment(_m, invoiceId, existing, day: counts);
      return;
    }
    _m.invoiceMatchesStore[invoiceId] = part;
  }

  late final _payments = DemoInvoicePayments(_m);

  /// A payment recorded on its invoice in one step (`demo_invoice_payment.dart`).
  @override
  Future<InvoicePaymentTaken> takeInvoicePayment(InvoicePaymentRequest payment) => _payments.take(payment);

  /// #3671 — one payment over several invoices (`demo_payment_apply.dart`).
  @override
  Future<PaymentApplied> applyPaymentToInvoices({
    required String workspaceId,
    required String paymentLedgerId,
    required List<PaymentAllocation> allocations,
    String note = '',
  }) => applyPaymentInDemo(
    _m,
    matchInvoice,
    paymentLedgerId: paymentLedgerId,
    allocations: allocations,
    note: note,
  );

  /// #3671 — what each open invoice of the payer can take now
  /// (`demo_payment_apply.dart`).
  @override
  Future<List<InvoiceCapacity>> paymentInvoiceCapacity({
    required String workspaceId,
    required String paymentLedgerId,
  }) async => paymentCapacityInDemo(_m, paymentLedgerId);
}
