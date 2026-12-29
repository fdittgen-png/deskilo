// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bills the cash of the Demo's drawers paid: recorded as paid with the cash entry, or waiting with the reason, with
// the answers of till_bills_waiting_v1, till_bill_settle_v1 and till_bill_link_v1.
import '../../codes/dk_code.dart';
import '../../data/server_error.dart';
import '../../ids/request_id.dart';
import '../../trace/trace_logger.dart';
import 'purchases/demo_purchases_domain.dart';
import 'till/demo_drawer_rules.dart';
import 'till/demo_drawer_store.dart';
import 'till/demo_till_domain.dart';

/// The bills paid from the drawers kept in [_s].
class DemoTillBills implements TillBillsRepository {
  DemoTillBills(this._s, {required this.currency});

  final DemoDrawerStore _s;

  /// The purchases of the space, wired by it.
  PurchaseRepository Function()? purchases;

  /// Whether the person records outgoing payments, wired by the space.
  bool Function() mayPay = () => true;

  /// The currency the tills count in.
  final String currency;

  /// The space whose entries a command is about: a command names the entry alone.
  String _workspaceId = 'ws-1';
  final _done = <String, ({String asked, TillBillAnswer answer})>{};

  /// The entries that name a bill.
  Iterable<DemoDrawerEntry> get _entries =>
      _s.sessions.values.expand((s) => s.entries).where((e) => e.purchase != null);

  /// The payable of the bill of [e]; null while it is not approved, or once it is gone.
  Future<PayableRow?> _payable(DemoDrawerEntry e) async {
    final owed = await purchases?.call().fetchPayables(_workspaceId);
    return owed?.where((r) => r.obligation.purchaseId == e.purchase).firstOrNull;
  }

  /// What of the money of [e] no standing payment of [o] is.
  int _left(DemoDrawerEntry e, PurchaseObligation? o) => (o?.allocations ?? const <SettlementAllocation>[])
      .where((a) => e.payments.contains(a.id) && !a.reversed)
      .fold(e.amount, (left, a) => left - a.amountCents);

  /// Why the money of [e] cannot be recorded for [o] now; null when it can.
  TillBillBlock? _block(PurchaseObligation? o) => switch (o) {
    _ when !mayPay() => TillBillBlock.notAllowed,
    null => TillBillBlock.notApproved,
    PurchaseObligation(state: ObligationState.held) => TillBillBlock.held,
    PurchaseObligation(state: ObligationState.cancelled) => TillBillBlock.notOpen,
    PurchaseObligation(currency: final c) when c != currency => TillBillBlock.currency,
    PurchaseObligation(remainingCents: <= 0) => TillBillBlock.paid,
    _ => null,
  };

  /// The payments of [o] in cash, recorded by hand, that may be the money of [e].
  List<SettlementAllocation> _byHand(DemoDrawerEntry e, PurchaseObligation? o) {
    final taken = {for (final x in _entries) ...x.payments};
    final left = _left(e, o);
    return [
      for (final a in o?.allocations ?? const <SettlementAllocation>[])
        if (a.method == PaymentMethod.cash.wire && !a.isReversal && !a.reversed)
          if (!taken.contains(a.id) && a.amountCents == left) a,
    ];
  }

  @override
  Future<List<TillBillWaiting>> waiting(String workspaceId) async {
    _workspaceId = workspaceId;
    if (!mayPay()) throw demoDrawerRefused(DkCode.dkn01, 'you may not record outgoing payments');
    final rows = <TillBillWaiting>[];
    for (final e in _entries) {
      final row = await _payable(e);
      final o = row?.obligation;
      if (_left(e, o) <= 0) continue;
      rows.add(
        TillBillWaiting(
          entryId: e.id,
          day: e.day!,
          leftCents: _left(e, o),
          currency: currency,
          purchaseId: e.purchase!,
          supplier: o?.creditorName ?? '',
          reference: row?.purchase.reference ?? '',
          block: _block(o),
          payments: [
            for (final a in _byHand(e, o)) (paymentId: a.id, paidOn: a.paidOn ?? e.day!, amountCents: a.amountCents),
          ],
        ),
      );
    }
    return rows..sort((a, b) => a.day.compareTo(b.day));
  }

  /// The bill of [entry], just paid out, recorded as paid; never a refusal, for the money has left the drawer. Null
  /// where the space keeps no purchases.
  Future<TillBillAnswer?> payAtDrawer(String workspaceId, DemoDrawerEntry entry) async {
    if (purchases == null) return null;
    _workspaceId = workspaceId;
    final o = (await _payable(entry))?.obligation;
    if (_block(o) case final block?) return TillBillAnswer.waits(block);
    try {
      return await _pay(entry, o!, newRequestId());
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the bill paid from the drawer was not recorded', error: e, stackTrace: st);
      // the rule on one's own decisions is the one refusal of a payment with this code
      final another = serverErrorCode(e) == DkCode.dkx11;
      return TillBillAnswer.waits(another ? TillBillBlock.otherPerson : TillBillBlock.refused);
    }
  }

  /// Records what [e] has left as a payment of [o], as far as the bill is owed.
  Future<TillBillAnswer> _pay(DemoDrawerEntry e, PurchaseObligation o, String requestId) async {
    final left = _left(e, o);
    final cents = left < o.remainingCents ? left : o.remainingCents;
    final before = {for (final a in o.allocations) a.id};
    final paid = await purchases!().recordReimbursement(
      _workspaceId,
      ReimbursementCommand(
        obligationId: o.id,
        amountCents: cents,
        revision: o.revision,
        requestId: '$requestId:bill',
        paidOn: e.day!,
        method: PaymentMethod.cash,
        creditorKind: o.creditorKind,
      ),
    );
    e.payments.addAll([for (final a in paid.allocations) if (!before.contains(a.id)) a.id]);
    return TillBillAnswer.settled(amountCents: cents, leftCents: left - cents);
  }

  /// Does [act] on the entry [entryId] once for each [requestId], which asked for [asked].
  Future<TillBillAnswer> _once(
    String entryId,
    String requestId,
    String asked,
    Future<TillBillAnswer> Function(DemoDrawerEntry entry, PurchaseObligation? bill) act,
  ) async {
    if (_done[requestId] case final done?) {
      if (done.asked == asked) return done.answer;
      throw demoDrawerRefused(DkCode.dkg30, 'this request id was already used for a different request');
    }
    final entry = _entries.where((e) => e.id == entryId).firstOrNull;
    if (entry == null || !mayPay()) throw demoDrawerRefused(DkCode.dkn01, 'you may not record outgoing payments');
    final answer = await act(entry, (await _payable(entry))?.obligation);
    _done[requestId] = (asked: asked, answer: answer);
    return answer;
  }

  @override
  Future<TillBillAnswer> settle(String entryId, {required String requestId}) =>
      _once(entryId, requestId, 'settle $entryId', (entry, bill) async {
        if (_left(entry, bill) <= 0) {
          throw demoDrawerRefused(DkCode.dkd01, 'this paid-out is already recorded for its bill');
        }
        if (_block(bill) case final block?) {
          final code = block == TillBillBlock.held ? DkCode.dkx10 : DkCode.dkg11;
          throw demoDrawerRefused(code, 'this bill is not open', reason: block.wire);
        }
        return _pay(entry, bill!, requestId);
      });

  @override
  Future<TillBillAnswer> link(String entryId, {required String paymentId, required String requestId}) =>
      _once(entryId, requestId, 'link $entryId $paymentId', (entry, bill) async {
        final payment = _byHand(entry, bill).where((a) => a.id == paymentId).firstOrNull;
        if (payment == null) {
          throw demoDrawerRefused(
            DkCode.dkg11,
            'this payment is not the money of this paid-out',
            reason: TillBillBlock.notThisMoney.wire,
          );
        }
        entry.payments.add(payment.id);
        return TillBillAnswer.settled(amountCents: payment.amountCents, leftCents: _left(entry, bill));
      });
}
