// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/command_receipt.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/money/domain/invoice_commands.dart';
import 'package:deskilo/features/money/domain/invoicing_wizard.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../demo_money.dart';
import 'demo_issuing.dart';
import 'demo_payment_apply.dart';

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
      _m.invoiceQueries.buyers.of?.call(memberId) ??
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
    final lines = demoTaxedLines(_m, [
      for (final l in _m.derivedLines(memberId, period))
        if (lineBelongsTo(l, kind)) l,
    ]); // #4833 at the space's rate in force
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
      period: period,
      title: period,
      lines: lines,
      totalCents: total,
      currency: currency,
      memberName: buyer.name,
      memberAddress: buyer.address,
      workspaceName: seller.name,
      workspaceAddress: seller.address,
      issuerName: seller.issuer,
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
                    amountCents: entry.kind == LedgerKind.credit
                        ? -entry.amountCents
                        : entry.amountCents,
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

  @override
  Future<void> voidInvoice(String invoiceId) async {
    final i = _m.invoices.indexWhere((inv) => inv.id == invoiceId);
    if (i < 0) throw StateError('unknown invoice');
    // 0068 — a paid invoice is definitive.
    if (_m.invoiceMatchesStore.containsKey(invoiceId)) {
      throw const PostgrestException(message: 'invoice is matched', code: DkCode.dki04);
    }
    if (_m.invoices[i].isVoided) throw StateError('invoice already voided');
    // #4558 (1043) -- an invoice its credit notes correct is never also marked erroneous.
    if (_m.invoices.any((c) => c.creditOfInvoiceId == invoiceId && !c.isVoided)) {
      throw const PostgrestException(message: 'invoice is credited', code: DkCode.dki04, details: '{"reason": "credited"}');
    }
    _m.invoices[i] = _m.invoices[i].copyWith(
      voidedAt: _m.clock(),
      voidedByName: demoActorOf(_m),
    );
  }

  @override
  Future<void> remindInvoice(String invoiceId) async {
    final invoice = _m.invoices.where((i) => i.id == invoiceId).firstOrNull;
    if (invoice == null) throw StateError('unknown invoice');
    if (invoice.isVoided) throw const PostgrestException(message: 'invoice is voided', code: DkCode.dki03);
    // #1913 — the server refuses a held invoice; so does the demo.
    if (_m.dunningHolds.containsKey(invoiceId)) {
      throw StateError('this invoice is on hold');
    }
    final match = _m.invoiceMatchesStore[invoiceId];
    final due = invoiceBalanceOf(invoice, match, all: _m.invoices, matches: _m.invoiceMatchesStore).remainingCents;
    if (due <= 0 || match?.pending == true) {
      throw StateError('no collectible balance');
    }
    final history = _m.invoiceReminders.putIfAbsent(invoiceId, () => []);
    _m.reminderAmounts[(invoiceId, history.length)] = (cents: due, currency: invoice.currency);
    history.add(_m.clock());
  }

  @override
  Future<void> settleCreditInvoice(String invoiceId, {String note = ''}) async {
    final invoice = _m.invoices.where((i) => i.id == invoiceId).firstOrNull;
    if (invoice == null) throw StateError('unknown invoice');
    if (invoice.totalCents >= 0) throw StateError('not a credit note');
    if (_m.invoiceMatchesStore.containsKey(invoiceId)) {
      throw const PostgrestException(message: 'invoice already matched', code: DkCode.dki06);
    }
    final cents = demoRefundDue(_m, invoice);
    if (cents <= 0) {
      throw const PostgrestException(
        message: 'nothing is to be paid back on this credit note',
        code: DkCode.dki11,
      );
    }
    final trimmed = note.trim();
    _m.ledger.add(
      LedgerEntry(
        id: 'ledger-refund-${_m.ledger.length + 1}',
        memberId: invoice.memberId,
        kind: LedgerKind.charge,
        category: LedgerCategory.refund,
        amountCents: cents,
        description:
            'Refund ${invoice.number}'
            '${trimmed.isEmpty ? '' : ' — $trimmed'}',
        period: yearMonth(_m.clock().year, _m.clock().month),
        createdAt: _m.clock(),
      ),
    );
    _m.invoiceMatchesStore[invoiceId] = InvoiceMatch(
      invoiceId: invoiceId,
      paidCents: cents,
      resolution: MatchResolution.refunded.wire,
      note: trimmed,
      status: (_m.matchPolicyConfigured ? MatchStatus.pending : MatchStatus.confirmed).wire,
      matchedAt: _m.clock(),
      byName: demoActorOf(_m),
    );
  }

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
    // #512 — a credit baked into an issued invoice was spent there.
    if (_m.invoices.any(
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
      _creditTheRest(invoice, paymentLedgerId, paidCents - dueCents, trimmed);
    }
    _m.usePayment(paymentLedgerId, paidCents);
    if (additional) {
      // #506 — the aggregate grows; full settlement flips the state.
      _m.invoiceMatchesStore[invoiceId] = InvoiceMatch(
        invoiceId: invoiceId,
        paidCents: existing.paidCents + paidCents,
        resolution: resolution.wire,
        note: trimmed.isEmpty ? existing.note : trimmed,
        paymentLedgerId: paymentLedgerId,
        matchedAt: _m.clock(),
        byName: demoActorOf(_m),
      );
      return;
    }
    final eventId = _governedEvent(invoice, paidCents, resolution);
    _m.invoiceMatchesStore[invoiceId] = InvoiceMatch(
      invoiceId: invoiceId,
      paidCents: paidCents,
      resolution: resolution.wire,
      note: trimmed,
      status: (_m.matchPolicyConfigured ? MatchStatus.pending : MatchStatus.confirmed).wire,
      paymentLedgerId: paymentLedgerId,
      matchedAt: _m.clock(),
      byName: demoActorOf(_m),
      eventId: eventId,
    );
  }

  /// The credit note of [cents], what [paymentId] paid above what [invoice] owed; it remembers both, as the server's
  /// match row does.
  void _creditTheRest(Invoice invoice, String paymentId, int cents, String note) {
    final id = 'ledger-credit-${_m.ledger.length + 1}';
    _m.creditsMade[id] = (paymentId: paymentId, invoiceId: invoice.id);
    _m.ledger.add(
      LedgerEntry(
        id: id,
        memberId: invoice.memberId,
        kind: LedgerKind.credit,
        category: LedgerCategory.adjustment,
        amountCents: cents,
        description: 'Credit note ${invoice.number}${note.isEmpty ? '' : ' — $note'}',
        period: yearMonth(_m.clock().year, _m.clock().month),
        createdAt: _m.clock(),
      ),
    );
  }

  /// #841 — a governed match carries the event that has to be validated,
  /// exactly as invoice_matches.event_id does on the server, so the document
  /// can show who released it. Null when no policy governs matches.
  String? _governedEvent(Invoice invoice, int paidCents, MatchResolution resolution) {
    final eventRepository = _m.eventRepository;
    if (!_m.matchPolicyConfigured || eventRepository == null) return null;
    final eventId = 'invpay-${eventRepository.events.length + 1}';
    eventRepository.events.add(
      WorkspaceEvent(
        id: eventId,
        workspaceId: invoice.workspaceId,
        type: EventType.invoicePayment,
        action: EventAction.created,
        // #3293 — whoever recorded the match, not the first member.
        actorMemberId: eventRepository.respondingMemberId,
        subjectMemberId: invoice.memberId,
        payload: {
          'invoice_id': invoice.id,
          'paid_cents': paidCents,
          'resolution': resolution.wire,
        },
        status: EventStatus.pending,
        createdAt: _m.clock(),
      ),
    );
    return eventId;
  }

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
