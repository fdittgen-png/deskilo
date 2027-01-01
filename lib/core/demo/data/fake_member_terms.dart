// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3858 — the Demo's dated plan changes and pauses: the changes it holds,
// the months its invoices froze, and the dated commands (a share from a
// month's first day after the last invoiced month, as soon as possible or
// scheduled; a pause from a day until a day or until resumed), on the
// server's rules.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart' show Refusal;
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/validation/pending_validation.dart' show PendingValidationException;

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../ids/request_id.dart';
import 'demo_answered_requests.dart';
import 'demo_feature_gate.dart';
import 'demo_member_terms_domain.dart';
import 'demo_workspace_domain.dart' show WorkspacePermission;
import 'fake_workspace_members.dart';
import 'fake_workspace_state.dart';

/// How somebody stands in a Demo business: the status as it is sent, whether they are in or out, whether a membership of
/// theirs ended and on which day, and whether their leaving still waits for a decision.
typedef DemoStanding = ({String status, bool here, bool left, bool wasMember, DateTime? leftOn, bool waits});

/// A change of somebody's status in a Demo business that took effect, with its day.
typedef DemoStatusDay = ({DateTime day, MemberStatus from, MemberStatus to});

mixin FakeMemberTerms on FakeWorkspaceState, FakeWorkspaceMembers {
  /// #3858 — the Demo's dated plan changes and pauses.
  final memberTermChanges = <MemberTermChange>[];

  @override
  Future<List<MemberTermChange>> fetchMemberTermChanges(
    String workspaceId,
  ) async => List.of(memberTermChanges);

  /// #3858 — the months a standing subscription invoice froze, by member.
  final memberInvoicedMonths = <String, Set<DateTime>>{};

  @override
  Future<Map<String, Set<DateTime>>> fetchInvoicedMonths(
    String workspaceId,
  ) async => {
    for (final e in memberInvoicedMonths.entries) e.key: {...e.value},
  };

  /// #3858 — the day the demo's dated changes are measured from.
  Clock termClock = const SystemClock();

  /// The day each membership ended, as far as it is known; null: ended on a day nobody wrote down.
  final Map<String, DateTime?> membersLeftOn = {};

  /// The changes of each person's status that took effect during the visit, in their order.
  final Map<String, List<DemoStatusDay>> _statusDays = {};

  /// The changes of [memberId]'s status in the order of their days. The day in [membersLeftOn] stands for a leaving of
  /// before the visit, which left no change behind.
  List<DemoStatusDay> statusDaysOf(String memberId) {
    final kept = _statusDays[memberId] ?? const <DemoStatusDay>[];
    final left = membersLeftOn[memberId];
    return [
      if (left != null && !kept.any((d) => d.day == left && d.to == MemberStatus.exited))
        (day: left, from: MemberStatus.active, to: MemberStatus.exited),
      ...kept,
    ];
  }

  /// Keeps today as the day [memberId]'s status became [to], when that is a change of [from].
  void _keepStatusDay(String memberId, MemberStatus? from, MemberStatus to) {
    if (from == null || from == to) return;
    (_statusDays[memberId] ??= []).add((day: termToday, from: from, to: to));
  }

  /// The status of [memberId] now; null for whoever is not among the members.
  MemberStatus? _statusOf(String memberId) => memberRow(memberId)?.status;

  /// Decides on who asks to join, and keeps the day their status changed.
  @override
  Future<void> decideMemberJoin(
    String memberId, {
    required bool approve,
    String comment = '',
    String? expectedAccount,
  }) async {
    final before = _statusOf(memberId);
    await super.decideMemberJoin(memberId, approve: approve, comment: comment, expectedAccount: expectedAccount);
    if (_statusOf(memberId) case final after?) _keepStatusDay(memberId, before, after);
  }

  /// How [memberId] stands today; null for whoever is not among the members, and for a terminal.
  DemoStanding? standingOf(String memberId) {
    final member = [myMember, ...otherMembers].where((m) => m.id == memberId && !m.isKiosk).firstOrNull;
    if (member == null) return null;
    return (
      status: member.status.name,
      here: member.status == MemberStatus.active || member.status == MemberStatus.paused,
      left: member.status == MemberStatus.exited,
      wasMember: membersLeftOn.containsKey(memberId),
      leftOn: membersLeftOn[memberId],
      waits: leavingWaits.contains(memberId),
    );
  }

  /// Whoever's leaving a validator still has to decide.
  final Set<String> leavingWaits = {};

  /// Whether a validator decides who leaves; the answer is then the one of the server for a request that waits.
  bool leavingNeedsValidator = false;

  /// What the next change of a status answers instead of making it, once.
  Object? failNextStatus;

  /// The request id of each change of a status that was asked for, in order; null for a call without one.
  final List<String?> statusRequests = [];

  /// What each request id asked for, and the event that waits for its decision; null when the change was made at once.
  final Map<String, ({String memberId, MemberStatus status, String? eventId})> _statusAnswers = {};

  /// Changes a status as the server does: the day a membership ends is kept, a leaving that needs a decision waits, and a
  /// request that was answered before gets that answer again.
  @override
  Future<void> updateMemberStatus(String memberId, MemberStatus status, {String? requestId}) async {
    statusRequests.add(requestId);
    final failure = failNextStatus;
    failNextStatus = null;
    if (failure != null) Error.throwWithStackTrace(failure, StackTrace.current);
    demoRequireRight(this, WorkspacePermission.manageMembers);
    if (_statusAnswers[requestId] case final kept?) {
      if (kept.memberId != memberId || kept.status != status) {
        throw const Refusal(code: DkCode.dkg30, message: 'this request id already holds another request');
      }
      if (kept.eventId case final eventId?) throw PendingValidationException(eventId);
      return;
    }
    void keep(String? eventId) {
      if (requestId != null) _statusAnswers[requestId] = (memberId: memberId, status: status, eventId: eventId);
    }

    _refuseWaiting(memberId);
    _refuseOwner(memberId);
    final before = _statusOf(memberId);
    if (before == MemberStatus.exited && status == MemberStatus.paused) {
      throw const PostgrestException(message: 'a member who left comes back as a new member', code: DkCode.dkm01);
    }
    if (askReturn case final takeBack? when before == MemberStatus.exited && status == MemberStatus.active) {
      final eventId = await takeBack(memberId);
      keep(eventId);
      if (eventId != null) throw PendingValidationException(eventId);
      return;
    }
    final leaves = _leaves(before, status);
    if (leaves && leavingNeedsValidator) {
      leavingWaits.add(memberId);
      final eventId = 'leaving-$memberId';
      keep(eventId);
      throw PendingValidationException(eventId);
    }
    if (before != null) {
      if (askStatusChange?.call(memberId, before: before, after: status) case final eventId?) {
        keep(eventId);
        throw PendingValidationException(eventId);
      }
    }
    await applyMemberStatus(memberId, status);
    keep(null);
  }

  /// Whether the change from [before] to [after] ends a membership.
  static bool _leaves(MemberStatus? before, MemberStatus after) =>
      after == MemberStatus.exited && (before == MemberStatus.active || before == MemberStatus.paused);

  /// Refuses a change of the status of somebody who waits to be let in: the join decision lets them in.
  void _refuseWaiting(String memberId) {
    if (_statusOf(memberId) != MemberStatus.pending) return;
    throw const PostgrestException(
      message: 'whoever waits to be let in is let in by the join decision',
      code: DkCode.dkm02,
    );
  }

  /// Lets [memberId] in again as a new member: with a new member's share and none of the rights of before.
  Future<void> letInAsNew(String memberId) async {
    Member fresh(Member m) => m.copyWith(isAdmin: false, coOwner: CoOwnerStatus.none, subscriptionPct: 100);
    if (myMember.id == memberId) myMember = fresh(myMember);
    otherMembers.setAll(0, [for (final m in otherMembers) if (m.id == memberId) fresh(m) else m]);
    await applyMemberStatus(memberId, MemberStatus.active);
  }

  /// Refuses a change of the status of an owner, who hands the business over first.
  void _refuseOwner(String memberId) {
    if (!(memberRow(memberId)?.isOwner ?? false)) return;
    throw const PostgrestException(message: 'an owner hands the workspace over first', code: DkCode.dkn01);
  }

  /// Gives [memberId] the status [status] today: what follows a change that nobody has to confirm, and a decision.
  Future<void> applyMemberStatus(String memberId, MemberStatus status) async {
    final before = _statusOf(memberId);
    await super.updateMemberStatus(memberId, status);
    _keepStatusDay(memberId, before, status);
    if (_leaves(before, status)) membersLeftOn[memberId] = termToday;
  }

  /// Changes a share as the server does with the same request: it waits where the business has it confirmed.
  @override
  Future<void> updateMemberSubscription(String memberId, int pct, {String? requestId}) async {
    final answer = await requestMemberShare(memberId, pct, requestId: requestId ?? newRequestId());
    if (answer.state == MemberTermState.pending) throw PendingValidationException('share-$memberId');
  }

  /// Today in the calendar the Demo's dated changes are measured in.
  DateTime get termToday {
    final now = termClock.now();
    return DateTime(now.year, now.month, now.day);
  }

  /// The first day after the last invoiced month from [on]'s month on.
  DateTime _earliestOpen(String memberId, DateTime on) => earliestShareDay(
    on,
    memberInvoicedMonths[memberId] ?? const <DateTime>{},
  );

  /// How a change that nobody has to confirm any more stands when it is due on [on].
  MemberTermState _stateOn(DateTime on) => on.isAfter(termToday) ? MemberTermState.scheduled : MemberTermState.applied;

  /// A new change of the share of [memberId] to [pct], due on [on].
  MemberTermChange _shareTerm(String memberId, DateTime on, int pct) => MemberTermChange(
    id: 'term-${memberTermChanges.length + 1}',
    memberId: memberId,
    kind: MemberTermKind.share,
    toPct: pct,
    dueOn: on,
    state: _stateOn(on),
  );

  /// One end of the pause [group] of [memberId], due on [on]: its start, or with [status] active its end. It stands as
  /// pending when it [waits] for a decision.
  MemberTermChange _pauseTerm(String memberId, DateTime on, MemberStatus status, String group, {required bool waits}) =>
      MemberTermChange(
        id: 'term-${memberTermChanges.length + 1}',
        memberId: memberId,
        kind: MemberTermKind.status,
        toStatus: status.name,
        dueOn: on,
        state: waits ? MemberTermState.pending : _stateOn(on),
        groupId: group,
      );

  /// Asks for the share [pct] for [memberId]: it waits where the business has
  /// a rule for changes of plan, else it holds as [applyMemberShare] says.
  @override
  Future<MemberTermAnswer> requestMemberShare(String memberId, int pct, {required String requestId}) async {
    demoRequireRight(this, WorkspacePermission.manageMembers);
    final had = _sharesAsked.answerTo(requestId, (memberId, pct));
    return had ?? _sharesAsked.keep(requestId, (memberId, pct), await _askShare(memberId, pct));
  }

  /// The shares asked for, by the request of each.
  final _sharesAsked = DemoAnsweredRequests<MemberTermAnswer>();

  Future<MemberTermAnswer> _askShare(String memberId, int pct) async {
    final before = [myMember, ...otherMembers]
        .where((m) => m.id == memberId)
        .firstOrNull
        ?.subscriptionPct;
    if (before != null &&
        (askShareChange?.call(memberId, before: before, after: pct) ?? false)) {
      return const MemberTermAnswer(state: MemberTermState.pending);
    }
    return applyMemberShare(memberId, pct);
  }

  /// Asks for the share [pct] for each of [people]: for how many it holds
  /// now, and for how many it waits.
  Future<({int changed, int waiting})> requestMemberShares(
    List<String> people,
    int pct,
  ) async {
    var waiting = 0;
    for (final id in people) {
      final answer = await requestMemberShare(id, pct, requestId: newRequestId());
      if (answer.state == MemberTermState.pending) waiting++;
    }
    return (changed: people.length - waiting, waiting: waiting);
  }

  /// Gives [memberId] the share [pct] from the first month not invoiced.
  Future<MemberTermAnswer> applyMemberShare(String memberId, int pct) async {
    final today = termToday;
    final on = _earliestOpen(memberId, today);
    final dated = _shareTerm(memberId, on, pct);
    // written by the immediate command, not scheduled by a person
    final change = MemberTermChange(
      id: dated.id,
      memberId: memberId,
      kind: MemberTermKind.share,
      toPct: pct,
      dueOn: on,
      state: dated.state,
      scheduled: false,
    );
    memberTermChanges.add(change);
    if (change.state == MemberTermState.applied) {
      await super.updateMemberSubscription(memberId, pct);
    }
    return MemberTermAnswer(state: change.state, effectiveOn: on);
  }

  @override
  Future<MemberTermAnswer> scheduleMemberShare(
    String memberId,
    int pct,
    DateTime on,
    String requestId,
  ) async {
    final today = termToday;
    final open = _earliestOpen(memberId, today);
    if (on.isBefore(today) && on != open) throw MemberTermDateRefused(open);
    final earliest = _earliestOpen(memberId, on);
    if (earliest.isAfter(DateTime(on.year, on.month))) {
      throw MemberTermDateRefused(earliest);
    }
    if (on.day != 1) {
      throw MemberTermDateRefused(
        _earliestOpen(memberId, DateTime(on.year, on.month + 1)),
      );
    }
    final change = _shareTerm(memberId, on, pct);
    memberTermChanges.add(change);
    if (change.state == MemberTermState.applied) {
      await super.updateMemberSubscription(memberId, pct);
    }
    return MemberTermAnswer(state: change.state, effectiveOn: on);
  }

  @override
  Future<MemberTermAnswer> scheduleMemberPause(
    String memberId,
    DateTime from,
    DateTime? until,
    String requestId,
  ) async {
    demoRequireRight(this, WorkspacePermission.manageMembers);
    _refuseWaiting(memberId);
    _refuseOwner(memberId);
    if (from.isBefore(termToday)) throw MemberTermDateRefused(termToday);
    final group = 'pause-${memberTermChanges.length + 1}';
    final waits =
        askPlannedPause?.call(
          memberId,
          before: _statusOf(memberId) ?? MemberStatus.active,
          changeId: 'term-${memberTermChanges.length + 1}',
          from: from,
          until: until,
        ) ??
        false;
    final start = _pauseTerm(memberId, from, MemberStatus.paused, group, waits: waits);
    memberTermChanges.add(start);
    if (until != null) {
      memberTermChanges.add(_pauseTerm(memberId, until, MemberStatus.active, group, waits: waits));
    }
    if (start.state == MemberTermState.applied) {
      await applyMemberStatus(memberId, MemberStatus.paused);
    }
    final money = pauseMoneyOf(
      from,
      until,
      invoiced: memberInvoicedMonths[memberId] ?? const {},
    );
    return MemberTermAnswer(
      state: start.state,
      effectiveOn: from,
      charged: money.charged,
      firstFree: money.free.isEmpty ? null : money.free.first,
    );
  }

  /// Ends the waiting of the planned pause [changeId]: once [accepted] its start and its end hold from their days, none
  /// before today, and a start that is due pauses the member; declined, both are dropped.
  Future<void> decidePlannedPause(String changeId, {required bool accepted}) async {
    final start = memberTermChanges.where((c) => c.id == changeId && c.state == MemberTermState.pending).firstOrNull;
    if (start == null) return;
    final today = termToday;
    final from = start.dueOn.isBefore(today) ? today : start.dueOn;
    final next = DateTime(from.year, from.month, from.day + 1);
    for (var i = 0; i < memberTermChanges.length; i++) {
      final change = memberTermChanges[i];
      if (change.groupId != start.groupId || change.state != MemberTermState.pending) continue;
      final on = change.id == changeId ? from : (change.dueOn.isBefore(next) ? next : change.dueOn);
      memberTermChanges[i] = MemberTermChange(
        id: change.id,
        memberId: change.memberId,
        kind: change.kind,
        toStatus: change.toStatus,
        dueOn: accepted ? on : change.dueOn,
        state: accepted ? _stateOn(on) : MemberTermState.refused,
        reason: accepted ? '' : 'not approved',
        groupId: change.groupId,
      );
    }
    if (accepted && !from.isAfter(today)) await applyMemberStatus(start.memberId, MemberStatus.paused);
  }
}
