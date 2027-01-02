// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367, #4373, #4576, #4614 -- the Demo drawer's sessions and cash: a session opened with its float, the sales it
// takes in (cash, card, offline), cash paid in and out (signed by a German TSE), the expected cash (blind unless the
// person may see the finances) and a session closed with its count and the reason for a difference.
import '../../../codes/dk_code.dart';
import '../../../codes/pg_code.dart';
import 'demo_drawer_rules.dart';
import 'demo_drawer_setup.dart';
import 'demo_drawer_store.dart';
import 'demo_second_person.dart';
import 'demo_till_domain.dart';
import 'demo_till_setup.dart';

class DemoDrawerCash {
  DemoDrawerCash(this._t, this._s);

  final DemoDrawerSetup _t;
  final DemoDrawerStore _s;

  /// Pays the bill an entry names, wired by the space that keeps the bills; null where it keeps none.
  Future<TillBillAnswer?> Function(String workspaceId, DemoDrawerEntry entry)? payBill;

  /// Whether a session is open on [tillId]: what a sale needs when the sessions are on.
  bool hasOpenSession(String tillId) => _s.openOn(tillId) != null;

  /// A cash sale of [amountMinor] made on [tillId]'s open session.
  void recordCashSale(String tillId, int amountMinor, {String number = ''}) {
    final s = _s.openOn(tillId);
    if (s == null) return;
    s.cashSales += amountMinor;
    if (number.isNotEmpty) s.receipts.add(number);
  }

  /// #4576 -- a card sale of [amountMinor] made on [tillId]'s open session: in the day's sales, never in the drawer.
  void recordCardSale(String tillId, int amountMinor, {String number = ''}) {
    final s = _s.openOn(tillId);
    if (s == null) return;
    s.cardSales += amountMinor;
    if (number.isNotEmpty) s.receipts.add(number);
  }

  /// #4867 -- a sale of [grossMinor] (its tax [taxMinor] at [vatPercent]) on [tillId]'s open session, taken as
  /// [cashMinor] in cash, [voucherMinor] in meal vouchers and the rest by card: the cash goes into the drawer, all of it into the day's sales.
  void recordSale(
    String tillId, {
    required int grossMinor,
    required int taxMinor,
    required num vatPercent,
    required int cashMinor,
    int voucherMinor = 0,
    String number = '',
  }) {
    final s = _s.openOn(tillId);
    if (s == null) return;
    final r = s.byRate[vatPercent];
    s
      ..cashSales += cashMinor
      ..voucherSales += voucherMinor
      ..cardSales += grossMinor - cashMinor - voucherMinor;
    s.byRate[vatPercent] = (gross: (r?.gross ?? 0) + grossMinor, tax: (r?.tax ?? 0) + taxMinor);
    if (number.isNotEmpty) s.receipts.add(number);
  }

  /// #4867 -- a correction of [grossMinor] of a sale made on [tillId], in the open session's day.
  void recordCorrection(String tillId, int grossMinor, {String number = ''}) {
    final s = _s.openOn(tillId);
    if (s == null) return;
    s.corrections += grossMinor;
    if (number.isNotEmpty) s.receipts.add(number);
  }

  /// #4868 -- money given back on [tillId]: [amountMinor] by [kind]; cash leaves the drawer, so the expected cash falls.
  void recordRefund(String tillId, String kind, int amountMinor) {
    final s = _s.openOn(tillId);
    if (s == null) return;
    if (kind == 'cash') s.cashRefunds += amountMinor;
    s.refunds[kind] = (s.refunds[kind] ?? 0) + amountMinor;
  }

  /// #4373 -- whether [sessionId] is a session still open: an offline sale is sent into it, and a closed one takes nothing.
  bool sessionIsOpen(String sessionId) =>
      _s.sessions[sessionId]?.closed == false;

  /// #4373 -- an offline sale reaches the session it was made in: an accepted one is a cash sale of it, a refused one leaves its
  /// cash in the drawer count.
  void recordOfflineSale(
    String sessionId, {
    required int cashMinor,
    required bool accepted,
    String number = '',
  }) {
    final s = _s.sessions[sessionId];
    if (s == null || s.closed) return;
    if (accepted) {
      s.cashSales += cashMinor;
      if (number.isNotEmpty) s.receipts.add(number);
    } else {
      s.offlineRefused += cashMinor;
    }
  }

  Future<DrawerOpened> openSession(
    String workspaceId, {
    required String requestId,
    required String tillId,
    required int floatMinor,
    Denominations? denominations,
  }) async {
    if (_s.answered[requestId] != null) return _s.replayed(requestId);
    demoDrawerCountedInTill(_t.currency, _s.till(tillId), denominations);
    if (floatMinor < 0) {
      throw demoDrawerRefused(
        PgCode.invalidParameterValue,
        'a session is opened with its float',
      );
    }
    if (_t.rules().byDenomination && denominations?.totalMinor != floatMinor) {
      throw demoDrawerRefused(
        DkCode.dkl13,
        'the float is counted by denomination and adds up',
        reason: 'denominations',
      );
    }
    final till = _s.tills.where((t) => t.id == tillId).firstOrNull;
    if (till == null || !till.active) {
      throw demoDrawerRefused(
        DkCode.dkl12,
        'not an active till of this business',
        reason: 'till_unknown',
      );
    }
    if (_s.openOn(tillId) != null) {
      throw demoDrawerRefused(
        DkCode.dkl12,
        'this till is already open',
        reason: 'already_open',
        more: {'till_id': tillId},
      );
    }
    final session = DemoDrawerSession(
      _s.id('session'),
      tillId,
      floatMinor,
      _t.me(),
    );
    _s.sessions[session.id] = session;
    return _s.answered[requestId] = DrawerOpened(
      sessionId: session.id,
      tillId: tillId,
      floatMinor: floatMinor,
    );
  }

  /// An active reason of [process], by its code, or the refusal the server gives.
  void _reasonOnList(String code, CashReasonProcess process) {
    if (!_s.reasons.any(
      (r) => r.code == code.trim() && r.offeredFor(process),
    )) {
      throw demoDrawerRefused(
        DkCode.dkl13,
        'this reason is not on the business\'s list',
        reason: 'reason_unknown',
      );
    }
  }

  Future<DrawerEntryMade> cashEntry(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required DrawerEntry entry,
  }) async {
    final (kind, amountMinor, reason) = (
      entry.kind,
      entry.amountMinor,
      entry.reason,
    );
    if (_s.answered[requestId] != null) return _s.replayed(requestId);
    if (amountMinor <= 0) {
      throw demoDrawerRefused(
        PgCode.invalidParameterValue,
        'an entry has an amount',
      );
    }
    _reasonOnList(reason, CashReasonProcess.ofEntryKind(kind));
    final session = _s.open(sessionId);
    final limit = _t.rules().paidOutLimitMinor;
    if (kind == 'paid_out' &&
        limit > 0 &&
        amountMinor > limit &&
        !_t.canRecordOutgoing()) {
      throw demoDrawerRefused(
        DkCode.dkl13,
        'a paid-out above the limit',
        reason: 'above_limit',
        more: {'limit_minor': '$limit'},
      );
    }
    final id = _s.id('entry');
    final day = demoTillStamp(_t.clock, 0);
    final made = DemoDrawerEntry(kind, amountMinor, purchase: entry.purchaseDocumentId, id: id, day: day);
    session.entries.add(made);
    final signer = _t.tse;
    if (signer != null) {
      final signedMinor = kind == 'paid_in' ? amountMinor : -amountMinor;
      _t.signedEntries[id] = signer.sign(
        number: id,
        at: demoTillStamp(_t.clock, 9), // #4819 the Demo's day, as its receipts
        grossMinor: signedMinor,
        currency: _t.currency,
        kind: 'AVTransfer',
      );
    }
    return _s.answered[requestId] = DrawerEntryMade(
      entryId: id,
      kind: kind,
      amountMinor: amountMinor,
      bill: made.purchase == null ? null : await payBill?.call(workspaceId, made),
    );
  }

  /// #4614 -- the Leipzig till's morning: the front counter opened with its float, and change paid in, signed by its
  /// TSE.
  Future<void> seedSignedFloat(String workspaceId) async {
    final opened = await openSession(
      workspaceId,
      requestId: 'tse-float-open',
      tillId: demoDrawerTills.first.id,
      floatMinor: 15000,
    );
    await cashEntry(
      workspaceId,
      requestId: 'tse-float-change',
      sessionId: opened.sessionId,
      entry: const DrawerEntry(
        kind: 'paid_in',
        amountMinor: 5000,
        reason: 'change',
      ),
    );
  }

  Future<DrawerCash> expected(
    String workspaceId, {
    required String sessionId,
  }) async {
    final s = _s.sessions[sessionId];
    if (s == null) {
      throw demoDrawerRefused(
        DkCode.dkl12,
        'not a session of this business',
        reason: 'session_unknown',
      );
    }
    if (!_t.canSeeFinances() && (s.closed || _t.rules().blindCount)) {
      throw demoDrawerRefused(DkCode.dkn01, 'the drawer is counted blind');
    }
    return DrawerCash(
      sessionId: s.id,
      state: s.closed ? 'closed' : 'open',
      floatMinor: s.floatMinor,
      cashSalesMinor: s.cashSales,
      cashRefundsMinor: s.cashRefunds,
      paidInMinor: s.sum('paid_in'),
      paidOutMinor: s.sum('paid_out'),
      unresolvedCardMinor: 0,
      expectedMinor: s.expected,
    );
  }

  Future<DrawerClosed> closeSession(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required DrawerCount count,
    String? approvalId,
  }) async {
    final (countedMinor, bankedMinor, denominations, differenceReason) = (
      count.countedMinor,
      count.bankedMinor,
      count.denominations,
      count.differenceReason,
    );
    if (_s.answered[requestId] != null) return _s.replayed(requestId);
    if (countedMinor < 0 || bankedMinor < 0 || bankedMinor > countedMinor) {
      throw demoDrawerRefused(
        PgCode.invalidParameterValue,
        'a session is closed with its count',
      );
    }
    if (_t.rules().byDenomination &&
        denominations?.totalMinor != countedMinor) {
      throw demoDrawerRefused(
        DkCode.dkl13,
        'the drawer is counted by denomination and adds up',
        reason: 'denominations',
      );
    }
    final s = _s.open(sessionId);
    demoDrawerCountedInTill(_t.currency, _s.till(s.tillId), denominations);
    final difference = countedMinor - s.expected;
    if (difference != 0 && (differenceReason ?? '').trim().isEmpty) {
      throw demoDrawerRefused(
        DkCode.dkl13,
        'a difference is closed with its reason',
        reason: 'difference_reason',
        more: _t.canSeeFinances()
            ? {'difference_minor': '$difference'}
            : const {},
      );
    }
    if ((differenceReason ?? '').trim().isNotEmpty) {
      _reasonOnList(differenceReason!, CashReasonProcess.countDifference);
    }
    // waited for only when somebody is asked: an ordinary close stays one step
    final second = !_t.second.wanted(TillSecondPersonAction.cashDifference, difference)
        ? DemoSecondPerson.nobody
        : await _t.second.check(
            workspaceId,
            TillSecondPersonAsk(
              requestId: requestId,
              action: TillSecondPersonAction.cashDifference,
              subjectId: s.id,
              amountMinor: countedMinor,
            ),
            measuredMinor: difference,
            currency: _t.currency,
            reference: _s.till(s.tillId)?.name ?? '',
            approvalId: approvalId,
          );
    s
      ..second = second
      ..closed = true
      ..counted = countedMinor
      ..banked = bankedMinor
      ..reason = (differenceReason ?? '').trim()
      ..unsent = count.unsent;
    return _s.answered[requestId] = DrawerClosed(
      sessionId: s.id,
      expectedMinor: s.expected,
      countedMinor: countedMinor,
      differenceMinor: difference,
      bankedMinor: bankedMinor,
      unresolvedCardMinor: 0,
      approvedBy: second.approvedBy,
      decidedAlone: second.decidedAlone,
    );
  }

  /// #4367 -- a session opened on [tillId] with [floatMinor] for the Demo's seed, as an open keeps it; its id.
  String seedSession(String tillId, int floatMinor) {
    final s = DemoDrawerSession(_s.id('session'), tillId, floatMinor, _t.me());
    _s.sessions[s.id] = s;
    return s.id;
  }
}
