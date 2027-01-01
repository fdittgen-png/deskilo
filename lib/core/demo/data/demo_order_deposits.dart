// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money for a confirmed order in the Demo, through the space's own ledger and invoices: a payment recorded on an order,
// the deposit invoice its confirmation makes, a deposit asked before the money, and what taking a payment back does. The
// same checks in the same order as record_order_payment_v1, order_deposit_make, prepare_order_deposit_v1 and
// issue_order_deposit_v1 on the server.
import 'dart:math';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../../codes/dk_code.dart';
import '../../documents/deposit_wording.dart';
import '../../failure/app_failure.dart';
import '../demo_workspace_context.dart';
import 'demo_money.dart';
import 'demo_orders_domain.dart';
import 'demo_workspace_domain.dart';
import 'event_repository.dart';
import 'fake_customer_order_rows.dart';
import 'money/demo_invoice_standing.dart';
import 'money/demo_payment_apply.dart';
import 'money/demo_payment_day.dart';
import 'money/demo_waiting_match.dart' show demoPaidInClosedBooks;
import 'quotes/demo_invoice_through_money.dart';
import 'quotes/demo_quote_deposits.dart';
import 'quotes/demo_quotes_domain.dart';

/// What the deposits need of the repository that holds the orders.
typedef DemoOrderAccess = ({
  DemoOrderRow Function(String workspaceId, String orderId) find,
  Iterable<(String, DemoOrderRow)> Function() all,
  void Function(String call) check,
  String currency,
});

/// The draft a deposit was asked with, until it is issued.
typedef _Asked = ({String draftId, int revision, DepositAsk ask, String said, String digest});

/// The payments and the deposits of the orders of one Demo space.
class DemoOrderDeposits implements QuoteDepositPort, OrderPaymentsLeftOutReader {
  DemoOrderDeposits(this._orders, this._commands) {
    _money
      ..onPaymentCredited = _credited
      ..onPaymentBack = _takenBack;
  }

  final DemoOrderAccess _orders;
  final DemoStandaloneInvoiceCommands _commands;
  final Map<String, _Asked> _open = {};

  /// The name of a customer of a business as the business keeps it.
  String? Function(String workspaceId, String subjectId)? customerName;

  /// Whether what is recorded now happened before the visitor came: it asks no function of the business.
  bool _past = false;

  DemoMoney get _money => _commands.money;

  /// The revision of [o] in force, also while an amendment is open: money came in for what was confirmed.
  static DemoOrderRevision _inForce(DemoOrderRow o) => o.revisions.lastWhere((r) => r.confirmed && !r.superseded);

  /// The ledger credit of the payment [a]; null while it waits.
  String? _creditOf(DemoOrderAdvance a) => a.creditId ?? (a.confirmed ? a.paymentId : null);

  /// Whether [a] counts no more: refused, withdrawn, taken back at the bank or moved to another customer.
  bool _ended(DemoOrderAdvance a) {
    if (a.creditId case final credit?) {
      return _money.movedCredits.containsKey(credit) || !_money.ledger.any((e) => e.id == credit);
    }
    final event = _money.eventRepository?.events.where((e) => e.id == a.paymentId).firstOrNull;
    return !a.confirmed && event != null && !event.isPending;
  }

  /// What of the confirmed payment [a] no invoice used.
  int _left(DemoOrderAdvance a) {
    final credit = _creditOf(a);
    return credit == null || _ended(a) ? 0 : max(0, a.amountMinor - (_money.usedPaymentCents[credit] ?? 0));
  }

  /// What the deposits of [o] that stand come to, less what credit notes gave back.
  int standingMinor(DemoOrderRow o) =>
      _commands.deposits.takenOf(o.id, o.quoteId).values.fold(0, (sum, cents) => sum + cents);

  /// What was paid or asked in advance on [o]: every deposit that stands, and of its payments what no deposit took. A
  /// payment whose assignment was undone is the same money as what is open on the deposit made from it.
  int prepaidMinor(DemoOrderRow o) {
    final book = _commands.deposits;
    var sum = standingMinor(o);
    for (final a in o.advances.where((a) => !_ended(a))) {
      final credit = _creditOf(a);
      final used = credit == null ? 0 : book.paidWith(credit, orderId: o.id, quoteId: o.quoteId);
      final open = book
          .standingOf(orderId: o.id, quoteId: o.quoteId)
          .where((d) => credit != null && d.paymentId == credit)
          .fold(0, (sum, d) => sum + _dueOn(book.invoiceOf(d)));
      sum += max(0, a.amountMinor - used - open);
    }
    return sum;
  }

  /// Whether a payment on [o] gets a deposit invoice: a confirmed sale without a final invoice, where the country of the
  /// business knows one and it issues invoices of its own.
  bool _applies(String workspaceId, DemoOrderRow o) =>
      o.kind.type != OrderType.returnOrder &&
      o.status == OrderStatus.confirmed &&
      o.invoice == null &&
      _supported(workspaceId) &&
      _invoices(workspaceId);

  /// Why the business of [workspaceId] has no deposit invoice for money on an order, by the server's rule; null where it has
  /// one, or owes no VAT on that money.
  NoDepositReason? _noneReason(String workspaceId) => !_commands.deposits.chargesVat(workspaceId)
      ? null
      : !_supported(workspaceId)
      ? NoDepositReason.country
      : _invoices(workspaceId)
      ? null
      : NoDepositReason.switchedOff;

  bool _supported(String workspaceId) =>
      demoTaxReference().receivedDepositSupported(_commands.deposits.countryOf(workspaceId));

  bool _invoices(String workspaceId) =>
      _past || (_money.functions?.isOn(WorkspaceFeature.standaloneInvoicing, workspaceId) ?? true);

  /// The invoice of [o] as the money of the space holds it; null without one there.
  Invoice? _invoiceOf(DemoOrderRow o) => _money.invoices.where((i) => i.id == o.invoice?.id).firstOrNull;

  /// What the money of the space says of the invoice of [o], by the server's names; null where it does not hold one.
  Map<String, Object?>? invoiceJson(DemoOrderRow o) => switch (_invoiceOf(o)) {
    final invoice? => demoOrderInvoiceJson(_money, invoice),
    null => null,
  };

  /// What the order's payment says of its payments and deposits, by the server's names.
  Map<String, Object?> json(String workspaceId, DemoOrderRow o) {
    final left = [
      for (final a in o.advances)
        if (_left(a) > 0) (id: _creditOf(a)!, minor: _left(a), missing: a.depositMissing),
    ];
    final book = _commands.deposits;
    return {
      'advance_minor': left.fold<int>(0, (sum, a) => sum + a.minor),
      'advance_pending_minor': o.advances
          .where((a) => _creditOf(a) == null && !_ended(a))
          .fold<int>(0, (sum, a) => sum + a.amountMinor),
      'advances': [for (final a in left) {'payment_id': a.id, 'left_minor': a.minor}],
      'deposits': [
        for (final d in book.standingOf(orderId: o.id, quoteId: o.quoteId)) book.sayOfOrder(d),
      ],
      'deposits_apply': _applies(workspaceId, o),
      'deposits_none_reason': _noneReason(workspaceId)?.wire,
      'deposits_missing': [
        for (final a in left)
          if (a.missing case final missing?) {'payment_id': a.id, 'amount_minor': a.minor, 'missing': missing},
      ],
    };
  }

  /// Why the money that is left of [a] has no document, by the server's rule: the business before the payment.
  NoDepositReason _leftOutReason(String workspaceId, DemoOrderAdvance a) =>
      _noneReason(workspaceId) ??
      (_left(a) < a.amountMinor
          ? NoDepositReason.partUsed
          : a.depositMissing != null
          ? NoDepositReason.missing
          : NoDepositReason.notMade);

  @override
  Future<List<OrderPaymentLeftOut>> read(OrderPaymentsPeriod period) async {
    final ws = period.workspaceId;
    if (!_commands.deposits.chargesVat(ws)) return const [];
    return [
      for (final (at, o) in _orders.all())
        if (at == ws && o.status == OrderStatus.confirmed && o.invoice == null && o.kind.type != OrderType.returnOrder)
          for (final a in o.advances)
            if (_left(a) > 0 && !a.input.paidOn.isAfter(period.to))
              OrderPaymentLeftOut(
                orderId: o.id,
                orderReference: o.reference ?? '',
                paymentId: _creditOf(a)!,
                customer: customerName?.call(ws, o.subjectId) ?? '',
                day: a.input.paidOn,
                amountMinor: _left(a),
                currency: _orders.currency,
                reason: _leftOutReason(ws, a),
                missing: a.depositMissing ?? const [],
                earlier: a.input.paidOn.isBefore(period.from),
              ),
    ]..sort((a, b) => switch (a.day.compareTo(b.day)) {
      0 => compareDocumentNumbers(a.orderReference, b.orderReference),
      final days => days,
    });
  }

  /// What is still to be paid on the deposit [invoice]: what may be collected on it, or its own amount until the collective
  /// invoice that took it is paid.
  int _dueOn(Invoice invoice) {
    final standing = demoInvoiceStanding(_money, invoice);
    return standing.collector == null ? demoStillDue(_money, invoice) : standing.open;
  }

  /// Refuses while a deposit of [o] is unpaid: its money is recorded on that invoice, or on the collective invoice that took
  /// it, never on a second document.
  void _refuseUnpaid(DemoOrderRow o) {
    for (final d in _commands.deposits.standingOf(orderId: o.id, quoteId: o.quoteId)) {
      final invoice = _commands.deposits.invoiceOf(d);
      final due = _dueOn(invoice);
      if (due > 0) {
        throw OrderRefusal(
          OrderRefusalKind.depositUnpaid,
          missing: [demoInvoiceStanding(_money, invoice).collector?.number ?? invoice.number, '$due'],
        );
      }
    }
  }

  /// Refuses a payment of [amount] that [o] does not take, for the page and for the command alike.
  void _refusePayment(DemoOrderRow o, int amount) {
    if (o.kind.type == OrderType.returnOrder) throw const OrderRefusal(OrderRefusalKind.returnNotMoved);
    // the money of an invoice that was taken into a collective one is recorded there
    if (_invoiceOf(o) case final invoice?) {
      if (demoInvoiceStanding(_money, invoice).collector case final collector?) {
        throw OrderRefusal(OrderRefusalKind.collected, missing: [collector.number]);
      }
    }
    if (o.status != OrderStatus.confirmed || o.invoice != null) throw const OrderRefusal(OrderRefusalKind.state);
    if (_inForce(o).currencyOr(_orders.currency) != _orders.currency) {
      throw const OrderRefusal(OrderRefusalKind.incomplete, missing: ['currency']);
    }
    _refuseUnpaid(o);
    final left = max(0, _inForce(o).totalCents - prepaidMinor(o));
    if (amount > left) throw OrderRefusal(OrderRefusalKind.advanceTooHigh, missing: ['$left']);
  }

  /// The lines of a deposit of [amount] on [o], split over what each rate of the order in force still has.
  ({List<StandaloneLine> lines, List<String> kinds}) _made(
    String workspaceId,
    DemoOrderRow o,
    int amount, {
    num? percent,
  }) {
    final book = _commands.deposits;
    final rev = _inForce(o);
    final language = book.languageOf(workspaceId, o.subjectId);
    final label = depositLineLabel(
      orderDepositSubject(o.reference ?? '', percent: percent, language: language),
      language: language,
      arrhes: book.isArrhes(workspaceId, o.subjectId),
    );
    final parts = demoDepositSplit(rev.frozen, rev.lines, amount, taken: book.takenOf(o.id, o.quoteId));
    return (
      kinds: [for (final p in parts) p.kind],
      lines: demoDepositLines(parts, label, 'deposit-${o.id}-${book.asked.length + 1}', currency: _orders.currency),
    );
  }

  /// Works out the deposit invoice of [amount] on [o] with the real issuer's checks: its draft, its VAT and what is
  /// missing for it. It states the day [paidOn] the money came in, never one after today. Whoever only asks takes the draft
  /// away again.
  Future<({String draftId, int revision, int vat, List<String> missing})> _draft(
    String workspaceId,
    DemoOrderRow o,
    int amount,
    DateTime paidOn,
  ) async {
    if (amount > _inForce(o).totalCents - standingMinor(o)) {
      return (draftId: '', revision: 0, vat: 0, missing: const ['deposit_exceeds']);
    }
    final made = _made(workspaceId, o, amount);
    final today = _commands.today;
    final saved = await _commands.saveDraft(
      workspaceId: workspaceId,
      draft: StandaloneDraft(
        subjectMemberId: o.subjectId,
        serviceDate: paidOn.isAfter(today) ? today : paidOn,
        dueOn: today,
        buyerReference: _inForce(o).buyerReference,
        lines: made.lines,
      ),
    );
    _commands.deposits.askedFor[saved.draftId] = made.kinds;
    if (isoDay(paidOn).compareTo(isoDay(today)) < 0) _commands.deposits.receivedOn[saved.draftId] = paidOn;
    final built = _commands.build(workspaceId, saved.draftId);
    final lines = (built.preview?['lines'] as List?)?.cast<Map<String, Object?>>() ?? const [];
    return (
      draftId: saved.draftId,
      revision: saved.revision,
      vat: _commands.deposits.vatOf(lines),
      missing: built.missing,
    );
  }

  /// Takes the draft [id] of a deposit away, as the server rolls its dry run back.
  void _drop(String id) {
    _commands.drafts.remove(id);
    _commands.deposits.askedFor.remove(id);
    _commands.deposits.receivedOn.remove(id);
  }

  /// What [amount] that came in on [paidOn] makes on [o], as the page is told and the recording checks.
  Future<PaymentDeposit> _worked(String workspaceId, DemoOrderRow o, int amount, DateTime paidOn) async {
    if (!_applies(workspaceId, o)) return const PaymentDeposit(PaymentDepositState.none);
    final draft = await _draft(workspaceId, o, amount, paidOn);
    _drop(draft.draftId);
    return draft.missing.isEmpty
        ? PaymentDeposit(PaymentDepositState.made, vatMinor: draft.vat)
        : PaymentDeposit(PaymentDepositState.missing, missing: draft.missing);
  }

  /// What a payment of [amount] on the order [orderId] that came in on [paidOn] would make; nothing is recorded.
  Future<PaymentDeposit> paymentDeposit(String workspaceId, String orderId, int amount, DateTime paidOn) async {
    final o = _orders.find(workspaceId, orderId);
    if (amount <= 0) throw const OrderRefusal(OrderRefusalKind.incomplete, missing: ['amount']);
    _refusePayment(o, amount);
    return _worked(workspaceId, o, amount, paidOn);
  }

  /// Makes the deposit invoice that the payment [paymentId] of the order [orderId] is still missing, once.
  Future<PaymentDeposit> makeDeposit(String workspaceId, String orderId, String paymentId) async {
    final o = _orders.find(workspaceId, orderId);
    final a = o.advances.where((a) => _creditOf(a) == paymentId && !_ended(a)).firstOrNull;
    if (a == null) throw const OrderRefusal(OrderRefusalKind.state);
    return _make(workspaceId, o, a);
  }

  /// Records a payment on the order [orderId] as a request of the space, once under [requestId]. Where nobody has to
  /// confirm it, its deposit invoice is made at once.
  Future<String> record(String workspaceId, String orderId, OrderPaymentInput input, String requestId) async {
    final o = _orders.find(workspaceId, orderId);
    for (final (_, other) in _orders.all()) {
      final had = other.advances.where((a) => a.requestId == requestId).firstOrNull;
      if (had == null) continue;
      if (other.id != o.id || !had.says(input)) throw const Refusal(code: DkCode.dkc15);
      return had.paymentId;
    }
    _refusePayment(o, input.amountMinor);
    if (input.depositVatMinor case final shown?) {
      final now = await _worked(workspaceId, o, input.amountMinor, input.paidOn);
      if (now.state != PaymentDepositState.made || now.vatMinor != shown) {
        throw const OrderRefusal(OrderRefusalKind.depositVatChanged);
      }
    }
    if (demoPaidInClosedBooks(_money, input.paidOn)) throw const Refusal(code: DkCode.dkb08);
    final id = 'evt-order-payment-$requestId';
    final a = DemoOrderAdvance(paymentId: id, requestId: requestId, input: input);
    o.advances.add(a);
    if (_money.eventRepository case final FakeEventRepository events) {
      await events.record(
        events.invoicePayment(
          id: id,
          customerId: o.subjectId,
          payload: {
            'amount_cents': input.amountMinor,
            'note': input.note,
            'method': input.method.wireName,
            'paid_on': isoDay(input.paidOn),
            'period': yearMonth(input.paidOn.year, input.paidOn.month),
            'allocation_mode': 'explicit',
          },
        ),
      );
    }
    return id;
  }

  /// Records [input] on the order [orderId] as paid and confirmed before the visitor came: one credit in the ledger, and
  /// the deposit invoice it pays.
  Future<void> paidBeforeTheVisit(String workspaceId, String orderId, OrderPaymentInput input) async {
    final o = _orders.find(workspaceId, orderId);
    final id = 'pay-order-$orderId-${o.advances.length + 1}';
    _money.ledger.add(
      LedgerEntry(
        id: id,
        memberId: o.subjectId,
        kind: LedgerKind.credit,
        category: LedgerCategory.payment,
        amountCents: input.amountMinor,
        description: input.note,
        period: yearMonth(input.paidOn.year, input.paidOn.month),
        createdAt: input.paidOn,
        occurredOn: input.paidOn,
      ),
    );
    final a = DemoOrderAdvance(paymentId: id, requestId: id, input: input, confirmed: true);
    o.advances.add(a);
    _past = true;
    try {
      await _make(workspaceId, o, a);
    } finally {
      _past = false;
    }
  }

  /// The payment asked for by the event [eventId] was confirmed as the credit [creditId]: when it is one of an order, its
  /// deposit invoice is made.
  Future<void> _credited(String eventId, String creditId) async {
    for (final (workspaceId, o) in _orders.all()) {
      final a = o.advances.where((a) => a.paymentId == eventId).firstOrNull;
      if (a == null) continue;
      a.creditId = creditId;
      await _make(workspaceId, o, a);
      return;
    }
  }

  /// Makes the deposit invoice of the confirmed payment [a] of [o] and pays it with that payment, once. What the issuer
  /// misses is kept on the payment, which stays a credit.
  Future<PaymentDeposit> _make(String workspaceId, DemoOrderRow o, DemoOrderAdvance a) async {
    final book = _commands.deposits;
    final credit = _creditOf(a)!;
    if (book.asked.where((d) => d.paymentId == credit).firstOrNull case final had?) {
      return PaymentDeposit(PaymentDepositState.made, vatMinor: book.vatOf(had.lines));
    }
    if (!_applies(workspaceId, o) || _left(a) != a.amountMinor) return const PaymentDeposit(PaymentDepositState.none);
    final draft = await _draft(workspaceId, o, a.amountMinor, a.input.paidOn);
    if (draft.missing.isNotEmpty) {
      _drop(draft.draftId);
      a.depositMissing = draft.missing;
      return PaymentDeposit(PaymentDepositState.missing, missing: draft.missing);
    }
    final invoice = await _issue(workspaceId, o, draft, 'order-deposit-$credit', a.amountMinor,
        by: (paymentId: credit, percent: null));
    a.depositMissing = null;
    final document = _money.invoices.firstWhere((i) => i.id == invoice.invoiceId);
    final payment = _money.ledger.firstWhere((e) => e.id == credit);
    _money
      ..usePayment(credit, a.amountMinor)
      // the money was confirmed already: assigning it to its own deposit invoice asks nobody a second time
      ..invoiceMatchesStore[invoice.invoiceId] = InvoiceMatch(
        invoiceId: invoice.invoiceId,
        paidCents: a.amountMinor,
        resolution: MatchResolution.exact.wire,
        paymentLedgerId: credit,
        matchedAt: demoPaymentDay(_money, document, payment, ofOrder: true),
      );
    return PaymentDeposit(PaymentDepositState.made, vatMinor: draft.vat);
  }

  /// Issues the deposit [draft] of [o] and keeps it among the deposits of the space, [by] the payment that made it or the
  /// share that was asked.
  Future<StandaloneIssued> _issue(
    String workspaceId,
    DemoOrderRow o,
    ({String draftId, int revision, int vat, List<String> missing}) draft,
    String requestId,
    int amount, {
    ({String? paymentId, num? percent}) by = (paymentId: null, percent: null),
  }) async {
    final lines = _commands.build(workspaceId, draft.draftId).preview?['lines'] as List<Map<String, Object?>>?;
    final issued = await _commands.issue(
      workspaceId: workspaceId,
      draftId: draft.draftId,
      revision: draft.revision,
      requestId: requestId,
    );
    _commands.deposits.asked.add((
      // a deposit asked on the order of a quote is the quote's too; one that a payment made is the order's alone
      quoteId: by.paymentId == null ? o.quoteId : null,
      orderId: o.id,
      paymentId: by.paymentId,
      invoiceId: issued.invoiceId,
      percent: by.percent,
      amountCents: amount,
      askedOn: _commands.today,
      lines: lines ?? const [],
    ));
    return issued;
  }

  /// The payment [creditId] is taken back: the deposit made from it is credited in full, or, once a final invoice took it
  /// off or a credit note gave a part of it back, it is unpaid again.
  Future<void> _takenBack(String creditId) async {
    final book = _commands.deposits;
    final d = book.asked.where((d) => d.paymentId == creditId).firstOrNull;
    if (d == null) return;
    book.unpay(d.invoiceId, creditId);
    final invoice = book.invoiceOf(d);
    if (invoice.isVoided || book.deductedBy(d.invoiceId) != null) return;
    if (_money.invoices.any((c) => c.creditOfInvoiceId == d.invoiceId && !c.isVoided)) return;
    await _commands.issueCreditNote(
      workspaceId: invoice.workspaceId,
      invoiceId: d.invoiceId,
      requestId: 'order-deposit-back-$creditId',
      lines: [
        for (final l in creditableLines(invoice, _money.invoices)) (lineId: l.lineId, quantity: l.left.toString()),
      ],
    );
  }

  /// The order a deposit is asked on, refused in the server's order where none can be asked.
  DemoOrderRow _askable(String workspaceId, String orderId) {
    if (!_invoices(workspaceId)) throw const QuoteRefusal(QuoteRefusalKind.featureOff);
    final o = _orders.find(workspaceId, orderId);
    refuseDepositBeforeMoney(_commands.deposits.countryOf(workspaceId));
    if (!_applies(workspaceId, o)) throw const QuoteRefusal(QuoteRefusalKind.state);
    _refuseUnpaid(o);
    return o;
  }

  /// The amount of [ask] on [o], refused above what neither a deposit nor a payment holds of its total yet.
  int _amountOf(DemoOrderRow o, DepositAsk ask) {
    final total = _inForce(o).totalCents;
    final amount = switch (ask) {
      DepositShare(:final percent) => demoDepositShare(total, percent),
      DepositAmount(:final cents) => cents,
    };
    final left = max(0, total - prepaidMinor(o));
    if (amount <= 0 || amount > left) {
      throw QuoteDepositRefusal(QuoteDepositRefusalKind.amount, belowCents: left + 1);
    }
    return amount;
  }

  static num? _percentOf(DepositAsk ask) => switch (ask) {
    DepositShare(:final percent) => percent,
    DepositAmount() => null,
  };

  @override
  Future<QuoteConversionPrep> prepare(
    String workspaceId,
    String quoteId, {
    required DepositAsk ask,
    required DateTime dueOn,
  }) async {
    _orders.check('prepareDeposit');
    final o = _askable(workspaceId, quoteId);
    final amount = _amountOf(o, ask);
    final made = _made(workspaceId, o, amount, percent: _percentOf(ask));
    final before = _open[o.id];
    final prepared = await demoPrepareInvoice(
      _commands,
      workspaceId,
      StandaloneDraft(
        draftId: before?.draftId,
        revision: before?.revision,
        subjectMemberId: o.subjectId,
        serviceDate: _commands.today,
        dueOn: dueOn,
        buyerReference: _inForce(o).buyerReference,
        lines: made.lines,
      ),
      (totalCents: amount, currency: _orders.currency, digestKey: 'deposit-${o.id}'),
      deposit: (kinds: made.kinds, quoteId: null, orderId: o.id),
    );
    _open[o.id] = (
      draftId: prepared.draftId,
      revision: prepared.prep.draftRevision,
      ask: ask,
      said: demoDepositSaying(made.lines),
      digest: prepared.digest,
    );
    return prepared.prep;
  }

  @override
  Future<QuoteConverted> issue(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async {
    _orders.check('issueDeposit');
    // a request answered before gives the same answer, also after the deposit was given back
    if (_money.invoiceReceipts['$workspaceId|$requestId'] case final known?) {
      final number = _money.invoices.firstWhere((i) => i.id == known).number;
      return QuoteConverted(invoiceId: known, number: number, replayed: true);
    }
    final o = _askable(workspaceId, quoteId);
    final open = _open[o.id] ?? (throw const QuoteRefusal(QuoteRefusalKind.state));
    if (open.revision != draftRevision) throw const QuoteRefusal(QuoteRefusalKind.stale);
    final amount = _amountOf(o, open.ask);
    final percent = _percentOf(open.ask);
    // an order amended or paid since the preview makes another deposit
    if (demoDepositSaying(_made(workspaceId, o, amount, percent: percent).lines) != open.said) {
      throw const QuoteRefusal(QuoteRefusalKind.stale);
    }
    if (open.digest.isNotEmpty && reviewedDigest != open.digest) {
      throw QuoteRefusal(QuoteRefusalKind.needsReview, detail: open.digest);
    }
    final draft = (draftId: open.draftId, revision: draftRevision, vat: 0, missing: const <String>[]);
    final issued = await _issue(workspaceId, o, draft, requestId, amount, by: (paymentId: null, percent: percent));
    _open.remove(o.id);
    return QuoteConverted(invoiceId: issued.invoiceId, number: issued.number, replayed: false);
  }
}
