// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk's four tasks in memory, for the Demo and the tests, as the server does them, over the one store of what each
// person holds. A sale writes an invoice and its pass counts from the day that invoice is paid, or at once where it is sold
// to be paid later; it ends with a cancelled invoice, and is refused while the invoices to customers are switched off. A freeze moves the end by as many days, a use is given back once, and a
// request sent again after a lost answer is answered once.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../domain/membership_month.dart';
import '../domain/roster_payment.dart';
import '../domain/session_desk_customers.dart';
import '../domain/session_desk_tasks.dart';
import '../domain/session_holdings.dart';
import '../domain/session_products.dart';
import 'in_memory_place_payments.dart' show HeldPasses;
import 'in_memory_session_subscriptions.dart';

/// Writes the invoice of a sale of a product to a client, in the store the memory's business keeps, and answers its id.
/// [month] is the month it is for (`YYYY-MM`), for a membership asked every month.
typedef PassInvoice = Future<String> Function(
  String workspaceId, {
  required String requestId,
  required String holderId,
  required SessionProduct product,
  String? month,
});

/// What decides the tasks the caller may run: whether the session passes are on, and the caller's rights.
typedef DeskTaskRights = ({bool passesOn, Set<WorkspacePermission> held});

/// A pass sold: the invoice that pays for it, the days it is valid from its payment (null: no end), and whether it was sold
/// valid at once and paid later.
typedef _Sale = ({String invoiceId, int? days, bool onCredit, bool monthly});

/// Where a held thing stands and the days it is valid, set together (no last day: no end).
typedef _Standing = ({HeldState state, DateTime from, DateTime? until});

/// Runs the desk's tasks on what the people of one business hold, and keeps it.
class InMemorySessionDeskTasks implements DeskTasksPort, HeldPasses {
  /// [products] reads a business's products, [invoicesOn] whether it writes invoices to customers, [invoice] writes the
  /// one of a sale and [paid] says whether it is paid; [today] is the business's day. [seed] is what a member holds
  /// when they are first read, [rights] what the caller may do (null: everything), [upcoming] whether a member's
  /// place in a session is still to come, and [categoryOf] the category of the service a session gives.
  InMemorySessionDeskTasks({
    required this.products,
    required this.invoicesOn,
    required this.invoice,
    required this.today,
    required this.paid,
    this.seed,
    this.rights,
    this.upcoming,
    this.categoryOf,
  });

  // The ports of whoever looks: the store outlives them, so they are set again when the person changes.
  Future<List<SessionProduct>> Function(String workspaceId) products;
  bool Function() invoicesOn;
  PassInvoice invoice;
  DateTime Function() today;
  bool Function(String invoiceId) paid;

  /// Whether an invoice was cancelled as a whole, which ends its pass (null: none ever is).
  bool Function(String invoiceId)? cancelled;
  List<HeldEntitlement> Function(String memberId, DateTime today)? seed;
  Future<DeskTaskRights> Function()? rights;
  bool Function(String sessionId, String memberId)? upcoming;

  /// The monthly subscriptions a member has when they are first read (null: none).
  List<HeldSubscription> Function(String memberId, DateTime today)? seedSubscriptions;
  String? Function(String sessionId)? categoryOf;

  /// What each member holds, by member id, and the sale behind each pass sold.
  final Map<String, List<HeldEntitlement>> _held = {};
  final Map<String, _Sale> _sales = {};

  /// The passes that ended because their invoice was cancelled: they are given back when it stands again.
  final Set<String> _ended = {};

  /// The session each use paid for, where it is known, and the uses given back.
  final Map<String, String> _sessionOf = {};
  final Set<String> _givenBack = {};
  int _taken = 0;

  /// The monthly subscriptions sold here, and the ends the desk set.
  final subscriptions = InMemorySessionSubscriptions();

  /// The requests answered, each with what it asked, and the answers of the give-backs.
  final Map<String, String> _answered = {};
  final Map<String, int?> _leftAnswered = {};

  /// What [memberId] holds: what they started with and what the desk gave them since, as its invoices stand now.
  List<HeldEntitlement> heldBy(String memberId) {
    final held = _held[memberId] ??= [
      for (final e in seed?.call(memberId, today()) ?? const <HeldEntitlement>[])
        // the Demo gives several members the same start: an id names one of them only
        _named(_find((o) => o.id == e.id) == null ? e : _with(e, id: '${e.id}-$memberId')),
    ];
    for (final (i, e) in held.indexed) {
      if (_sales[e.id] case final sale?) held[i] = _followed(e, sale);
    }
    return List.unmodifiable(held);
  }

  /// The monthly subscriptions of [memberId]; one whose month was taken back is over with it.
  List<HeldSubscription> subscriptionsOf(String memberId) {
    final held = heldBy(memberId);
    return subscriptions.of(memberId, held, started: seedSubscriptions?.call(memberId, today()) ?? const []);
  }

  /// The passes of [memberId] that can still be used, by id: what goes with them when two records are joined.
  List<String> usablePassesOf(String memberId) {
    final day = today();
    return [
      for (final e in heldBy(memberId))
        if (e.state != HeldState.revoked && (e.sessionsLeft ?? 1) > 0 && !e.endedOn(day)) e.id,
    ];
  }

  /// Gives the pass [id] to [memberId], who holds it from now on with what was used of it.
  void movePass(String id, String memberId) {
    heldBy(memberId); // whoever was not read yet starts with what they have
    for (final held in _held.values) {
      final i = held.indexWhere((e) => e.id == id);
      if (i < 0) continue;
      final pass = held.removeAt(i);
      _held[memberId]!.add(pass);
      return;
    }
  }

  /// How the pass [id] stands: what is left of it and how often it was used.
  String passStands(String id) {
    final e = _find((e) => e.id == id)?.$2;
    return e == null ? '' : '${e.state.name} ${e.sessionsLeft} ${e.uses.length}';
  }

  /// The same, as the desk's table says it: what is held or waits for its payment, the one that ends first first.
  List<DeskHolding> holdingsOf(String memberId) {
    final day = today();
    final shown = [
      for (final e in heldBy(memberId))
        if (e.state != HeldState.revoked && !e.endedOn(day)) e,
    ]..sort(_byEnd);
    return [
      for (final e in shown)
        DeskHolding(
          entitlementId: e.id,
          name: e.name,
          kind: e.kind,
          pending: e.state == HeldState.pending,
          sessionsLeft: e.sessionsLeft,
          validUntil: e.validUntil,
          frozenUntil: e.frozenOn(day)?.to,
        ),
    ];
  }

  /// The end first, an open end last.
  static int _byEnd(HeldEntitlement a, HeldEntitlement b) => switch ((a.validUntil, b.validUntil)) {
    (final x?, final y?) => x.compareTo(y),
    (null, null) => 0,
    (null, _) => 1,
    _ => -1,
  };

  /// [e] with an id for every session it paid for, so that the desk can give each back.
  static HeldEntitlement _named(HeldEntitlement e) => e.uses.isNotEmpty
      ? e
      : _with(e, uses: [for (final (i, day) in e.usedOn.indexed) HeldUse(id: '${e.id}-use-${i + 1}', day: day)]);

  /// The sold pass [e] as its invoice stands: no longer valid once that is cancelled, and given back when it stands again.
  HeldEntitlement _followed(HeldEntitlement e, _Sale sale) {
    HeldEntitlement standing(HeldState state) => _with(e, stands: (state: state, from: e.validFrom, until: e.validUntil));
    if (cancelled?.call(sale.invoiceId) ?? false) {
      if (e.state == HeldState.revoked) return e;
      _ended.add(e.id);
      return standing(HeldState.revoked);
    }
    if (!_ended.remove(e.id)) return _asPaid(e, sale);
    return _asPaid(standing(sale.onCredit || e.uses.isNotEmpty ? HeldState.active : HeldState.pending), sale);
  }

  /// The sold pass [e] as its payment stands: valid from the day it is paid, and waiting again when that payment is taken
  /// back before a session was used. One sold on credit never waits.
  HeldEntitlement _asPaid(HeldEntitlement e, _Sale sale) {
    final settled = paid(sale.invoiceId);
    if (settled && e.state == HeldState.pending) {
      // a month keeps its own days, whenever it is paid
      if (sale.monthly) return _with(e, stands: (state: HeldState.active, from: e.validFrom, until: e.validUntil));
      final from = today();
      return _with(e, stands: (state: HeldState.active, from: from, until: _lastDay(from, sale.days)));
    }
    if (settled || sale.onCredit || e.state != HeldState.active || e.uses.isNotEmpty) return e;
    return _with(e, stands: (state: HeldState.pending, from: e.validFrom, until: e.validUntil));
  }

  @override
  Future<void> sell(
    String workspaceId, {
    required String requestId,
    required String holderId,
    required String productId,
    String? creditReason,
    DateTime? start,
  }) async {
    await _mayRun(DeskTask.sell);
    if (_replayed(DeskTask.sell, requestId, '$holderId|$productId')) return;
    final product = await _product(workspaceId, productId);
    final day = today();
    if (start != null && !(product.monthly && (start == day || start == nextMonthStartOf(day)))) {
      throw _refused(DkCode.dko07, '{"reason": "subscription_start"}');
    }
    if (creditReason != null) {
      if (!((await rights?.call())?.held.contains(WorkspacePermission.manageBilling) ?? true)) throw _refused(DkCode.dkn01, '');
      _reasonGiven(creditReason, code: DkCode.dko07, missing: 'credit_reason');
    }
    // a pass without a price is handed out at once, without an invoice of zero
    if (product.priceMinor == 0) {
      _give(requestId, holderId, product, HeldState.active);
      _answered['${DeskTask.sell.name}|$requestId'] = '$holderId|$productId';
      return;
    }
    if (!invoicesOn()) throw _refused(DkCode.dki01, 'invoice_feature_disabled');
    final id = await invoice(workspaceId, requestId: requestId, holderId: holderId, product: product,
        month: product.monthly ? billingMonth(start ?? day) : null);
    final onCredit = creditReason != null;
    _give(requestId, holderId, product, onCredit ? HeldState.active : HeldState.pending,
        monthOf: product.monthly ? start ?? day : null);
    if (product.monthly) subscriptions.open(requestId, holderId, product, start ?? day);
    _sales['demo-given-$requestId'] = (invoiceId: id, days: product.validityDays, onCredit: onCredit, monthly: product.monthly);
    _answered['${DeskTask.sell.name}|$requestId'] = '$holderId|$productId';
  }

  /// Ends the subscription, for whoever issues invoices.
  @override
  Future<void> endSubscription(
    String workspaceId, {
    required String requestId,
    required String subscriptionId,
    required int revision,
    required DateTime from,
  }) async {
    final caller = await rights?.call();
    if (caller != null && !mayEndSubscriptions(passesOn: caller.passesOn, held: caller.held)) {
      throw _refused(DkCode.dkn01, '');
    }
    final held = [
      for (final memberId in [..._held.keys])
        for (final s in subscriptionsOf(memberId))
          if (s.id == subscriptionId) s,
    ].firstOrNull;
    subscriptions.end(requestId, held, revision: revision, from: from, today: today());
  }

  @override
  Future<void> grant(
    String workspaceId, {
    required String requestId,
    required String holderId,
    required String productId,
    required String reason,
  }) async {
    await _mayRun(DeskTask.grant);
    _reasonGiven(reason, code: DkCode.dko07, missing: 'grant_reason');
    if (_replayed(DeskTask.grant, requestId, null)) return;
    _give(requestId, holderId, await _product(workspaceId, productId), HeldState.active);
    _answered['${DeskTask.grant.name}|$requestId'] = '$holderId|$productId';
  }

  @override
  Future<void> freeze(
    String workspaceId, {
    required String requestId,
    required String entitlementId,
    required DateTime from,
    required DateTime to,
  }) async {
    await _mayRun(DeskTask.freeze);
    if (_replayed(DeskTask.freeze, requestId, null)) return;
    if (to.isBefore(from)) throw _refusedFor('dates');
    if (from.isBefore(today())) throw _refusedFor('in_the_past');
    final (memberId, e) = _find((e) => e.id == entitlementId) ?? (throw _refusedFor('not_active'));
    if (e.state != HeldState.active) throw _refusedFor('not_active');
    if (e.endedOn(from)) throw _refusedFor('expired');
    if (e.freezes.any((f) => !f.from.isAfter(to) && !from.isAfter(f.to))) throw _refusedFor('overlap');
    // a freeze takes its first and its last day, whatever hour the clocks change on between them
    final days = DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays + 1;
    _replace(
      memberId,
      _with(
        e,
        stands: (
          state: e.state,
          from: e.validFrom,
          until: switch (e.validUntil) {
            final end? => DateTime(end.year, end.month, end.day + days),
            null => null,
          },
        ),
        freezes: [...e.freezes, HeldFreeze(from: from, to: to)]..sort((a, b) => a.from.compareTo(b.from)),
      ),
    );
    _answered['${DeskTask.freeze.name}|$requestId'] = entitlementId;
  }

  @override
  Future<DeskGiveBackDone> giveBack(
    String workspaceId, {
    required String requestId,
    required String useId,
    required String reason,
  }) async {
    await _mayRun(DeskTask.giveBack);
    _reasonGiven(reason, code: DkCode.dko04, missing: 'give_back_shape');
    final asked = '$useId|${reason.trim()}';
    if (_replayed(DeskTask.giveBack, requestId, asked)) return (sessionsLeft: _leftAnswered[requestId], replayed: true);
    if (_givenBack.contains(useId)) throw _refusedFor('given_back');
    final (memberId, e) = _find((e) => e.uses.any((u) => u.id == useId)) ?? (throw _refusedFor('use_unknown'));
    if (e.state == HeldState.revoked) throw _refusedFor('revoked');
    if (_isUpcoming(useId, memberId)) throw _refusedFor('upcoming');
    final left = _restore(memberId, e, useId).sessionsLeft;
    _answered['${DeskTask.giveBack.name}|$requestId'] = asked;
    _leftAnswered[requestId] = left;
    return (sessionsLeft: left, replayed: false);
  }

  @override
  int classesLeftOf(String memberId, {String? sessionId}) => [
    for (final e in _paying(memberId, sessionId))
      if (e.kind.counted) e.sessionsLeft ?? 0,
  ].fold(0, (sum, left) => sum + left);

  @override
  PlacePaidBy? takeClass(String memberId, {String? sessionId}) {
    final e = _paying(memberId, sessionId).firstOrNull;
    if (e == null) return null;
    final id = 'demo-use-${++_taken}';
    if (sessionId != null) _sessionOf[id] = sessionId;
    final left = e.sessionsLeft == null ? null : e.sessionsLeft! - 1;
    _replace(memberId, _with(e, sessionsLeft: left, uses: [HeldUse(id: id, day: today()), ...e.uses]));
    return PlacePaidBy(switch (e.kind) {
      SessionProductKind.membership => PlacePaidKind.membership,
      SessionProductKind.trial => PlacePaidKind.trial,
      _ => PlacePaidKind.pass,
    }, left: left);
  }

  @override
  void returnClass(String memberId) {
    // the place cancelled is the last one still to come that a pass paid for
    for (final e in heldBy(memberId)) {
      final use = e.uses.where((u) => _isUpcoming(u.id, memberId)).firstOrNull ??
          e.uses.where((u) => _sessionOf.containsKey(u.id)).firstOrNull;
      if (use != null) {
        _restore(memberId, e, use.id);
        return;
      }
    }
  }

  /// Says that the use [useId] a member started with paid for [sessionId].
  void placed(String useId, String sessionId) => _sessionOf[useId] = sessionId;

  /// What [memberId] holds that pays for a class today, the one that ends first first: with [sessionId] only what covers
  /// that class.
  List<HeldEntitlement> _paying(String memberId, String? sessionId) {
    final day = today();
    final category = sessionId == null ? null : categoryOf?.call(sessionId);
    return [
      for (final e in heldBy(memberId))
        if (sessionId == null ? e.paysOn(day) : e.paysFor(day, categoryId: category)) e,
    ]..sort(_byEnd);
  }

  /// Whether the session the use [useId] of [memberId] paid for is still to come.
  bool _isUpcoming(String useId, String memberId) => switch (_sessionOf[useId]) {
    final session? => upcoming?.call(session, memberId) ?? false,
    null => false,
  };

  /// Takes [useId] off [e], a session more left on it where it counts them.
  HeldEntitlement _restore(String memberId, HeldEntitlement e, String useId) {
    final back = _with(
      e,
      sessionsLeft: e.sessionsLeft == null ? null : e.sessionsLeft! + 1,
      uses: [for (final u in e.uses) if (u.id != useId) u],
    );
    _givenBack.add(useId);
    _replace(memberId, back);
    return back;
  }

  /// The first held thing [test] accepts, with the member who holds it, among the members read so far.
  (String, HeldEntitlement)? _find(bool Function(HeldEntitlement e) test) {
    for (final memberId in [..._held.keys]) {
      if (heldBy(memberId).where(test).firstOrNull case final e?) return (memberId, e);
    }
    return null;
  }

  /// Keeps [next] in the place of what [memberId] held under its id.
  void _replace(String memberId, HeldEntitlement next) {
    final held = _held[memberId]!;
    held[held.indexWhere((e) => e.id == next.id)] = next;
  }

  /// The product [id] while it is on sale; refused as the server refuses one that is not.
  Future<SessionProduct> _product(String workspaceId, String id) async =>
      (await products(workspaceId)).where((p) => p.id == id && p.active).firstOrNull ??
      (throw _refused(DkCode.dko07, '{"reason": "product_unknown"}'));

  /// Keeps [product] as held by [holderId] from today, or for the calendar month of [monthOf].
  void _give(String requestId, String holderId, SessionProduct product, HeldState state, {DateTime? monthOf}) {
    final from = monthOf == null ? today() : DateTime(monthOf.year, monthOf.month);
    heldBy(holderId);
    _held[holderId]!.add(
      HeldEntitlement(
        id: 'demo-given-$requestId',
        kind: product.kind,
        name: product.name,
        state: state,
        validFrom: from,
        validUntil: monthOf == null ? _lastDay(from, product.validityDays) : monthEndOf(from),
        sessions: product.sessions,
        sessionsLeft: product.sessions,
        quotaPeriod: product.quotaPeriod,
        quota: product.quota,
        categoryIds: product.categoryIds,
      ),
    );
  }

  /// The last of [days] days that start [from]; null without an end.
  static DateTime? _lastDay(DateTime from, int? days) =>
      days == null ? null : DateTime(from.year, from.month, from.day + days - 1);

  /// [e] with what a task changed. The days used are always those of [uses].
  static HeldEntitlement _with(
    HeldEntitlement e, {
    String? id,
    _Standing? stands,
    int? sessionsLeft,
    List<HeldFreeze>? freezes,
    List<HeldUse>? uses,
  }) {
    final used = [...uses ?? e.uses]..sort((a, b) => b.day.compareTo(a.day));
    return HeldEntitlement(
      id: id ?? e.id,
      kind: e.kind,
      name: e.name,
      state: stands?.state ?? e.state,
      validFrom: stands?.from ?? e.validFrom,
      // a sale without an end stays one: nothing given keeps the end, a period given sets it
      validUntil: stands == null ? e.validUntil : stands.until,
      sessions: e.sessions,
      sessionsLeft: sessionsLeft ?? e.sessionsLeft,
      quotaPeriod: e.quotaPeriod,
      quota: e.quota,
      categoryIds: e.categoryIds,
      freezes: freezes ?? e.freezes,
      usedOn: [for (final u in used) u.day],
      uses: used,
    );
  }

  /// Refuses [task] to a caller without its right, or while the passes are off.
  Future<void> _mayRun(DeskTask task) async {
    final caller = await rights?.call();
    if (caller == null || deskTasksFor(passesOn: caller.passesOn, held: caller.held).contains(task)) return;
    throw _refused(DkCode.dkn01, '');
  }

  /// Refuses a [reason] that is missing, as [missing], or longer than the server keeps.
  static void _reasonGiven(String reason, {required String code, required String missing}) {
    final problem = deskReasonProblem(reason);
    if (problem == null) return;
    throw _refused(code, '{"reason": "${problem == DeskTaskProblem.reasonTooLong ? 'reason_too_long' : missing}"}');
  }

  /// Whether [requestId] was answered for [task] before; refused when it asked something else than [asked] (null: the
  /// server does not compare).
  bool _replayed(DeskTask task, String requestId, String? asked) {
    final before = _answered['${task.name}|$requestId'];
    if (before == null) return false;
    if (asked != null && asked != before) throw _refused(DkCode.dko10, '');
    return true;
  }

  /// The server's refusal of a freeze or a give-back for [reason].
  static PostgrestException _refusedFor(String reason) => _refused(DkCode.dko04, '{"reason": "$reason"}');

  /// The server's refusal [code] with [details].
  static PostgrestException _refused(String code, String details) =>
      PostgrestException(message: 'session desk task refused', code: code, details: details);
}
