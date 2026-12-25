// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's rule on a second person at the till, as the server keeps it: off, always or above the business's own
// limit, somebody else who holds the right types their PIN for this request, and who is the only holder goes on alone
// with an entry in the activity log.
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../../../text/collation.dart';
import '../purchases/demo_own_decisions.dart' show DemoDecider, DemoDecisionFacts;
import 'demo_till_domain.dart';

/// When a business wants a second person: `off`, `always` or `above` [limitMinor], as its settings hold it.
typedef DemoSecondPersonRule = ({String mode, int limitMinor});

/// What came of the question: who [approvedBy], by name, or that it was [decidedAlone]; neither when nobody was asked.
typedef DemoSecondPersonAnswer = ({String? approvedBy, bool decidedAlone});

/// An approval of the Demo: what was asked, what it measured, who gave it and whether it was used.
class _Approval {
  _Approval(this.ask, this.measuredMinor, this.askedBy, this.approverName);

  final TillSecondPersonAsk ask;
  final int measuredMinor;
  final String askedBy;
  final String approverName;
  bool used = false;
}

/// The second person of one Demo business, asked by its till for a refund and by its drawer for a close.
class DemoSecondPerson implements TillSecondPersonPort {
  /// The answer when the business wants nobody.
  static const DemoSecondPersonAnswer nobody = (approvedBy: null, decidedAlone: false);

  /// The PIN of everybody in the Demo. The Demo writes it beside each name, so that a visitor can go on.
  static const pin = '2468';

  /// The people of the business with their rights; null (a till that stands alone) asks nobody.
  Future<DemoDecisionFacts> Function(String workspaceId)? facts;

  /// The business's settings for an action, read when an act needs them.
  DemoSecondPersonRule Function(TillSecondPersonAction action) rule = (_) => (mode: 'off', limitMinor: 0);

  /// The signed-in member.
  String Function() me = () => 'demo-member';

  /// Whether a PIN is right, counted with the wrong ones of the discount's approvals: one lockout for both.
  TillApprovalRefusal? Function(String memberId, {required bool right}) countPin =
      (_, {required right}) => right ? null : TillApprovalRefusal.wrongPin;

  /// Files an entry of the activity log for a decision taken alone.
  void Function(String actorId, Map<String, Object?> payload)? record;

  /// The entries of the activity log about what was decided alone at the till.
  List<TillDecidedAlone> Function() log = () => const [];

  final Map<String, _Approval> _given = {};

  /// What each refused request measured, which its approval is given for.
  final Map<String, int> _measured = {};

  /// Every approval given, the earliest first: for what, over how much and by whom.
  Iterable<({TillSecondPersonAsk ask, String approvedBy, bool used})> get approvals =>
      _given.values.map((a) => (ask: a.ask, approvedBy: a.approverName, used: a.used));

  /// The right a second person needs for [action].
  static String rightFor(TillSecondPersonAction action) => switch (action) {
    TillSecondPersonAction.refund => 'recordOutgoingPayments',
    TillSecondPersonAction.cashDifference => 'viewFinances',
  };

  /// Whether the business wants a second person for [action] once it measures [measuredMinor].
  bool wanted(TillSecondPersonAction action, int measuredMinor) {
    final r = rule(action);
    if (facts == null || r.mode == 'off' || measuredMinor == 0) return false;
    return r.mode == 'always' || measuredMinor.abs() > r.limitMinor;
  }

  /// Holds [ask] to the rule, measured by [measuredMinor]: refused until [approvalId] fits, used up when it does, and
  /// recorded with its [reference] and [currency] when nobody else could approve.
  Future<DemoSecondPersonAnswer> check(
    String workspaceId,
    TillSecondPersonAsk ask, {
    required int measuredMinor,
    required String currency,
    required String reference,
    required String? approvalId,
  }) async {
    if (!wanted(ask.action, measuredMinor)) return nobody;
    final given = _given[approvalId];
    if (given != null && _fits(given, ask, measuredMinor)) {
      given.used = true;
      return (approvedBy: given.approverName, decidedAlone: false);
    }
    final people = await facts!(workspaceId);
    final holdsIt = people.people.any((p) => p.id == me() && p.rights.contains(rightFor(ask.action)));
    if (holdsIt && (_others(people, ask.action).isEmpty || people.practises)) {
      final r = rule(ask.action);
      final refund = ask.action == TillSecondPersonAction.refund;
      record?.call(me(), {
        'what': refund ? 'till_refund' : 'cash_difference',
        'amount_cents': refund ? ask.amountMinor : measuredMinor,
        'measured_cents': measuredMinor.abs(),
        'currency': currency,
        'reference': reference,
        if (r.mode == 'above') 'limit_cents': r.limitMinor,
      });
      return (approvedBy: null, decidedAlone: true);
    }
    _measured[ask.requestId] = measuredMinor;
    throw PostgrestException(
      message: 'a second person approves this at the till',
      code: DkCode.dkl24,
      details: jsonEncode({'reason': 'second_person', 'action': ask.action.wire}),
    );
  }

  /// Whether [given] is the unused approval of exactly this [ask], over the same money, for the person signed in.
  bool _fits(_Approval given, TillSecondPersonAsk ask, int measuredMinor) =>
      !given.used &&
      given.askedBy == me() &&
      given.measuredMinor == measuredMinor &&
      given.ask.requestId == ask.requestId &&
      given.ask.action == ask.action &&
      given.ask.subjectId == ask.subjectId &&
      given.ask.amountMinor == ask.amountMinor;

  /// Who else holds the right for [action], by name.
  List<DemoDecider> _others(DemoDecisionFacts people, TillSecondPersonAction action) => [
    for (final p in people.people)
      if (p.id != me() && p.rights.contains(rightFor(action))) p,
  ]..sort((a, b) => compareNames(a.name, b.name));

  @override
  Future<List<TillApprover>> secondPersons(String workspaceId, TillSecondPersonAction action) async => [
    if (facts != null)
      for (final p in _others(await facts!(workspaceId), action))
        TillApprover(memberId: p.id, name: '${p.name} (PIN $pin)'),
  ];

  @override
  Future<TillApproval> approveSecond(
    String workspaceId,
    TillSecondPersonAsk ask, {
    required String approverMemberId,
    required String pin,
  }) async {
    final others = facts == null ? const <DemoDecider>[] : _others(await facts!(workspaceId), ask.action);
    final who = others.where((p) => p.id == approverMemberId).firstOrNull;
    if (who == null) return const TillApprovalRefused(TillApprovalRefusal.notAllowed);
    final refused = countPin(who.id, right: pin == DemoSecondPerson.pin);
    if (refused != null) return TillApprovalRefused(refused);
    return TillApproved(_give(ask, _measured[ask.requestId] ?? ask.amountMinor, who.name));
  }

  /// Keeps the approval of [ask] by [name]; its id.
  String _give(TillSecondPersonAsk ask, int measuredMinor, String name) {
    final id = 'demo-second-person-${_given.length + 1}';
    _given[id] = _Approval(ask, measuredMinor, me(), name);
    return id;
  }

  /// An approval of [ask] by [name] used for [act], as the Demo's day begins with one: the rule may be in force
  /// already.
  Future<void> seedApproved(TillSecondPersonAsk ask, String name, Future<void> Function(String approvalId) act) async {
    final id = _give(ask, ask.amountMinor, name);
    await act(id);
    _given[id]!.used = true;
  }

  @override
  Future<List<TillDecidedAlone>> decidedAlone(
    String workspaceId, {
    required DateTime from,
    required DateTime until,
  }) async => [
    for (final d in log())
      if (!d.at.isBefore(from) && d.at.isBefore(until)) d,
  ];
}
