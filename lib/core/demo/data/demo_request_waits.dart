// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's own copy of who can answer a waiting request, for whom it waits, and which requests are taken back: the
// rules request_deciders, request_decided_alone, request_waits_json and request_withdrawable hold on a server.
import 'package:deskilo/features/events/domain/event_decision.dart';
import 'package:deskilo/features/events/domain/request_waits_from_json.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';

import 'event_visibility.dart';

/// One person of a space: their membership, the name the directory shows and the rights they hold now.
typedef DemoPerson = ({Member member, String name, Set<WorkspacePermission> rights});

/// Whether [me], who holds [held], reads [e] under its [rule]. With [ownCounts] off, having asked for it or being the
/// person it is about does not count.
bool demoReadsEvent(
  Member me,
  Set<WorkspacePermission> held,
  WorkspaceEvent e,
  ValidationPolicy rule, {
  bool ownCounts = true,
}) {
  if (me.status != MemberStatus.active) return false;
  // a privacy incident is read with managePrivacy held now, whoever recorded it or is asked to validate it
  if (e.type == EventType.privacyIncident && !held.contains(WorkspacePermission.managePrivacy)) return false;
  // an attempt not checked is read with viewFinances, whatever else would grant it
  if (e.type == EventType.paymentAttemptUnreadable && !held.contains(WorkspacePermission.viewFinances)) return false;
  if (ownCounts && (e.actorMemberId == me.id || e.subjectMemberId == me.id)) return true;
  if (eventTypeViewPermissions(e.type.dbName).any(held.contains)) return true;
  return rule.validatorScope == 'members' ||
      (rule.validatorScope == 'listed' && rule.eligibleAdminIds.contains(me.id));
}

/// The kinds of request taken back where they are listed; the others have a command of their own.
const _withdrawable = {
  EventType.commitmentVariance,
  EventType.expenseRepartition,
  EventType.invoiceIssue,
  EventType.invoiceVoid,
  EventType.invoiceWriteoff,
  EventType.leaseChange,
  EventType.matrixChange,
  EventType.paymentTermsChange,
  EventType.priceNegotiation,
  EventType.quota,
  EventType.refund,
  EventType.reservationDelete,
  EventType.roleChange,
  EventType.serviceCharge,
  EventType.sessionLateCheckIn,
  EventType.sessionSubstitute,
  EventType.usageCorrection,
  EventType.usageRecordDelete,
};

/// Whether [e] is taken back with `withdraw`. A planned pause or change of a share is cancelled where it was planned.
bool demoWithdrawable(WorkspaceEvent e) =>
    _withdrawable.contains(e.type) ||
    ((e.type == EventType.memberStatusChange || e.type == EventType.subscriptionChange) &&
        !e.payload.containsKey('change_id'));

/// What one space knows when it says who decides: its [people], its [policies] and the [decisions] taken.
class DemoRequestRules {
  const DemoRequestRules({required this.people, required this.policies, required this.decisions});

  final List<DemoPerson> people;
  final List<ValidationPolicy> policies;
  final List<EventDecision> decisions;

  ValidationPolicy _rule(WorkspaceEvent e) => policyFor(e.type.dbName, policies);

  Member? _member(String id) => people.where((p) => p.member.id == id).firstOrNull?.member;

  /// Whether the person [e] is about has the say on it. A payment for somebody without a login is the rule's to decide.
  bool _subjectDecides(WorkspaceEvent e) =>
      e.subjectDecides && !(e.type == EventType.payment && (_member(e.subjectMemberId)?.isManaged ?? false));

  /// Whether [rule] names [m], with or without a login. The owner always is.
  static bool _names(ValidationPolicy rule, Member m) =>
      m.isOwner ||
      switch (rule.validatorScope) {
        'members' => true,
        'listed' => rule.eligibleAdminIds.contains(m.id),
        'admins' =>
          m.isAdmin && rule.adminsMayValidate && (rule.eligibleAdminIds.isEmpty || rule.eligibleAdminIds.contains(m.id)),
        _ => false,
      };

  /// Whether [p], whom the rule names, has a login and may give a yes to [e] that counts.
  bool _mayAnswer(DemoPerson p, WorkspaceEvent e, ValidationPolicy rule) {
    if (p.member.isManaged) return false;
    if (p.member.isOwner) return true;
    // a rule for one person that asks for the owner's yes is the owner's to decide: no other yes completes it
    if (rule.ownerRequired && rule.requiredCount <= 1) return false;
    return demoReadsEvent(p.member, p.rights, e, rule, ownCounts: e.type != EventType.memberJoin);
  }

  /// The people other than whoever asked who can answer [e] now.
  Set<String> deciders(WorkspaceEvent e) {
    final rule = _rule(e);
    final named = [
      for (final p in people)
        if (p.member.status == MemberStatus.active && p.member.id != e.actorMemberId && _names(rule, p.member)) p,
    ];
    final bySubject = _subjectDecides(e);
    final subject = _member(e.subjectMemberId);
    // the person it is about answers for the rule only when it names nobody else
    final subjectForRule = !bySubject && named.every((p) => p.member.id == e.subjectMemberId);
    return {
      for (final p in named)
        if (_mayAnswer(p, e, rule) && (p.member.id != e.subjectMemberId || subjectForRule)) p.member.id,
      if (bySubject && subject != null && !subject.isManaged && subject.status == MemberStatus.active) subject.id,
    };
  }

  /// Whether [e] cannot be completed with the people in [yes], who gave a yes or could: too few of them, or without the
  /// owner or the person it is about where theirs is asked for.
  bool _short(WorkspaceEvent e, ValidationPolicy rule, Set<String> yes) =>
      yes.length < rule.requiredCount ||
      (rule.ownerRequired && !yes.any((id) => _member(id)?.isOwner ?? false)) ||
      (_subjectDecides(e) && !yes.contains(e.subjectMemberId));

  /// Of the people [able] to answer [e], those [reader] is told it waits for.
  Set<String> _missing(WorkspaceEvent e, Set<String> able, String reader, {required bool isAlone}) {
    final rule = _rule(e);
    final decided = {for (final d in decisions) if (d.eventId == e.id) d.memberId};
    // of one yes, that of the person it is about when theirs is the one that counts
    final onlySubject = _subjectDecides(e) && rule.requiredCount <= 1 && !rule.ownerRequired && !isAlone;
    return {
      for (final id in able)
        if (!decided.contains(id) &&
            // never the reader's own request waiting for the reader
            (id != reader || reader != e.actorMemberId) &&
            (!onlySubject || id == e.subjectMemberId))
          id,
    };
  }

  /// Whether [memberId], the owner who asked for [e], is the only one who can decide it under a rule for one person.
  bool alone(WorkspaceEvent e, String memberId) {
    final me = _member(memberId);
    return e.actorMemberId == memberId &&
        me != null &&
        me.isOwner &&
        me.status == MemberStatus.active &&
        _rule(e).requiredCount <= 1 &&
        deciders(e).isEmpty;
  }

  /// What [me] reads of the waiting request [e].
  RequestWaits waits(WorkspaceEvent e, DemoPerson me) {
    final rule = _rule(e);
    final asked = _member(e.actorMemberId);
    final isAlone = alone(e, e.actorMemberId);
    // the owner's own yes counts where the rule lets the owner decide their own, or where nobody else can
    final ownYes = rule.ownerMaySelfValidate && (asked?.isOwner ?? false) && asked!.status == MemberStatus.active;
    final able = {...deciders(e), if (isAlone || ownYes) e.actorMemberId};
    final yes = {
      ...able,
      for (final d in decisions)
        if (d.eventId == e.id && d.accept) ?d.memberId,
    };
    return RequestWaits(
      eventId: e.id,
      alone: isAlone,
      short: !isAlone && _short(e, rule, yes),
      required: rule.requiredCount,
      able: yes.length,
      canWithdraw: e.actorMemberId == me.member.id && demoWithdrawable(e),
      waits: _said(_missing(e, able, me.member.id, isAlone: isAlone), me),
    );
  }

  /// Who else than [me] decides the bills; null when [me] does not.
  ({List<String> who, int more})? bills(DemoPerson me) {
    if (!me.rights.contains(WorkspacePermission.approveExpenses)) return null;
    return _said({
      for (final p in people)
        if (p.member.id != me.member.id &&
            !p.member.isManaged &&
            p.rights.contains(WorkspacePermission.approveExpenses))
          p.member.id,
    }, me);
  }

  /// The people [ids] as [me] may know them: at most five names and how many more, or a number only.
  ({List<String> who, int more}) _said(Set<String> ids, DemoPerson me) {
    final mayName =
        me.rights.contains(WorkspacePermission.viewDirectory) || me.rights.contains(WorkspacePermission.manageMembers);
    final names = [
      if (mayName)
        for (final p in people)
          if (ids.contains(p.member.id) && p.name.isNotEmpty) p.name,
    ]..sort();
    final who = names.take(5).toList();
    return (who: who, more: ids.length - who.length);
  }
}
