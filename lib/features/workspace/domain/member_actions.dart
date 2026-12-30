// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which actions a viewer is offered for a member: one rule for each action, for the sheet of the members' list and for
// the member's page. Each rule asks for the right the server asks for when the action is sent.
//
// Pure Dart.
library;

import 'member.dart';
import 'workspace_feature.dart';
import 'workspace_permission.dart';

/// Whether [caller] may give anybody any role at all: the owner asks for
/// the Administrator role, manageRoles gives the workspace's own roles.
bool canGiveRoles(Member? caller, Set<WorkspacePermission> permissions) =>
    caller != null && (caller.actsAsOwner || permissions.contains(WorkspacePermission.manageRoles));

/// One action on a member that both surfaces offer, in the order the sheet lists them.
enum MemberAction {
  /// The financial agreement of the member, printed and shared.
  agreement,

  /// The conversation with the member.
  message,
  approveJoin,
  rejectJoin,

  /// A service or a consumption on the member's bill.
  service,
  subscription,
  negotiation,

  /// What happens once the month's allowance is used up.
  overage,
  reservationLimit,
  simultaneousLimit,

  /// The right to reserve a whole level.
  levelPermission,
  badges,
  addRole,
  makeAdminOrMember,

  /// Names the member co-owner, or no longer.
  coOwnerAppoint,

  /// Makes a co-owner a full owner.
  coOwnerActivate,
  kioskToggle,

  /// A terminal that becomes an ordinary account again by its own hand.
  kioskSelfRevert,
  pauseOrReactivate,
}

/// The two places that offer [MemberAction]s.
enum MemberActionSurface { sheet, page }

/// What the rules read: the member, the viewer's standing and rights, and the switches of the business.
class MemberActionFacts {
  /// The facts of [me], who holds [rights], looking at [member] in a business with [features] on.
  MemberActionFacts({
    required this.member,
    required Member? me,
    required this.rights,
    required this.features,
  }) : isSelf = me?.id == member.id,
       isOwner = me?.actsAsOwner ?? false,
       administers = me?.canAdminister ?? false,
       givesRoles = canGiveRoles(me, rights);

  /// The member the actions are for.
  final Member member;

  /// The record is the viewer's own.
  final bool isSelf;

  /// The viewer holds owner-level standing: an owner or an active co-owner.
  final bool isOwner;

  /// The viewer is an administrator or an owner.
  final bool administers;

  /// The viewer may give somebody a role.
  final bool givesRoles;

  /// The rights the viewer holds, by the matrix and by their roles.
  final Set<WorkspacePermission> rights;

  /// The switches that are on.
  final Set<WorkspaceFeature> features;

  /// Whether the member's membership runs.
  bool get active => member.status == MemberStatus.active;

  /// Whether the member is a person whose membership runs, and no terminal.
  bool get activePerson => active && !member.isKiosk;

  /// Whether the switch [feature] is on.
  bool on(WorkspaceFeature feature) => features.contains(feature);

  /// Whether the viewer holds [right].
  bool may(WorkspacePermission right) => rights.contains(right);

  /// Whether the viewer records services on other people's bills.
  bool get recordsServices => administers || may(WorkspacePermission.manageServices);

  /// Whether the viewer pauses memberships and changes subscriptions.
  bool get managesMembers => may(WorkspacePermission.manageMembers);

  /// Whether the viewer reads what other people pay.
  bool get readsFinances => may(WorkspacePermission.viewFinances) || may(WorkspacePermission.issueInvoices);

  /// Whether the viewer may give this member a role; nobody gives one to themselves.
  bool get givesThemARole => !isSelf && activePerson && givesRoles;

  /// Whether the viewer sets how much others may reserve; nobody sets their own.
  bool get setsAllowances =>
      !isSelf && activePerson && (administers || may(WorkspacePermission.manageReservations));

  /// Whether the viewer reads or proposes the member's own prices; nobody proposes their own.
  bool get readsNegotiations =>
      !isSelf &&
      activePerson &&
      (isOwner || may(WorkspacePermission.manageNegotiations) || may(WorkspacePermission.viewNegotiations));
}

/// Whether [action] is offered to the viewer of [f]: the one rule of each action.
bool _offers(MemberAction action, MemberActionFacts f) => switch (action) {
  MemberAction.approveJoin || MemberAction.rejectJoin => _joinDecision(f),
  MemberAction.agreement => _agreement(f),
  MemberAction.message => _message(f),
  MemberAction.service => _service(f),
  MemberAction.reservationLimit || MemberAction.simultaneousLimit => f.setsAllowances,
  MemberAction.levelPermission => f.on(WorkspaceFeature.levelBooking) && f.setsAllowances,
  MemberAction.negotiation => f.on(WorkspaceFeature.priceNegotiations) && f.readsNegotiations,
  MemberAction.badges => _badges(f),
  MemberAction.kioskToggle => _kioskToggle(f),
  MemberAction.kioskSelfRevert => f.isSelf && f.member.isKiosk,
  MemberAction.addRole => f.on(WorkspaceFeature.roleAssignment) && f.givesThemARole,
  MemberAction.subscription => f.managesMembers && !f.member.isKiosk && !f.member.isOnlyCustomer,
  MemberAction.pauseOrReactivate => _pauseOrReactivate(f),
  MemberAction.overage ||
  MemberAction.makeAdminOrMember ||
  MemberAction.coOwnerAppoint ||
  MemberAction.coOwnerActivate => f.isOwner && _ownersAction(action, f),
};

/// Who waits to be let in is decided on by whoever administers the business, never by themselves.
bool _joinDecision(MemberActionFacts f) => f.administers && !f.isSelf && f.member.status == MemberStatus.pending;

/// The agreement states the member's prices, which their statement tells: it is for oneself and for who reads the finances.
bool _agreement(MemberActionFacts f) =>
    f.on(WorkspaceFeature.memberReports) && f.activePerson && (f.isSelf || f.readsFinances);

/// Every member writes to every other; nobody reads a message to a managed member.
bool _message(MemberActionFacts f) =>
    f.on(WorkspaceFeature.memberNotifications) && !f.isSelf && f.activePerson && !f.member.isManaged;

/// A service is recorded for oneself, or for others by whoever may.
bool _service(MemberActionFacts f) =>
    f.on(WorkspaceFeature.services) && f.activePerson && (f.isSelf || f.recordsServices);

/// Badges are given and taken back by whoever operates the terminals.
bool _badges(MemberActionFacts f) =>
    f.may(WorkspacePermission.operateKiosk) && f.activePerson && !f.member.isOwner;

/// A membership is paused and taken up again by whoever manages the members. An owner hands the business over first, and
/// who left comes back as a new member; who waits to be let in is let in, or turned down, by the join decision alone.
bool _pauseOrReactivate(MemberActionFacts f) =>
    f.managesMembers &&
    !f.member.isOwner &&
    (f.member.status == MemberStatus.active || f.member.status == MemberStatus.paused);

/// An account becomes a terminal while the switch is on, and is taken back at any time. An owner's and a co-owner's never
/// does, also while the co-owner is only named.
bool _kioskToggle(MemberActionFacts f) =>
    f.may(WorkspacePermission.operateKiosk) &&
    !f.member.isOwner &&
    f.member.coOwner == CoOwnerStatus.none &&
    f.active &&
    (f.member.isKiosk || f.on(WorkspaceFeature.kioskMode));

/// Whether the state of the member of [f] takes [action], one of those only the owners are offered.
bool _ownersAction(MemberAction action, MemberActionFacts f) => switch (action) {
  MemberAction.overage => f.activePerson,
  // with roles that are given, the administrator is one of them
  MemberAction.makeAdminOrMember =>
    !f.on(WorkspaceFeature.roleAssignment) && f.activePerson && !f.member.isOwner,
  MemberAction.coOwnerAppoint =>
    f.on(WorkspaceFeature.coOwner) && !f.isSelf && f.activePerson && !f.member.isOwner,
  MemberAction.coOwnerActivate =>
    f.on(WorkspaceFeature.coOwner) && f.active && f.member.coOwner != CoOwnerStatus.none,
  _ => false,
};

/// Whether [surface] leaves out an action its rule would offer: the intended differences, all on the viewer's own record.
///
/// The sheet offers a terminal its own way back and no switch beside it. The page is also the profile a person meets of
/// themselves: their own services and their own agreement stand in Money, and only who does this for others has it here.
bool _leavesOut(MemberActionSurface surface, MemberAction action, MemberActionFacts f) =>
    f.isSelf &&
    switch ((surface, action)) {
      (MemberActionSurface.sheet, MemberAction.kioskToggle) => true,
      (MemberActionSurface.page, MemberAction.service) => !f.recordsServices,
      (MemberActionSurface.page, MemberAction.agreement) => !f.administers && !f.readsFinances,
      _ => false,
    };

/// The actions [surface] offers the viewer of [f], in the order of [MemberAction].
List<MemberAction> memberActionsOn(MemberActionSurface surface, MemberActionFacts f) => [
  for (final action in MemberAction.values)
    if (_offers(action, f) && !_leavesOut(surface, action, f)) action,
];

/// Whether the sheet has a row for the member's employment: with dated terms the way to its section for whoever reads a
/// part of it, without them the switch for the owners and for oneself. On the page the employment is a section.
bool offersEmploymentRow(MemberActionFacts f) => f.on(WorkspaceFeature.employees)
    ? !f.member.isKiosk &&
          (f.isSelf || f.isOwner || f.may(WorkspacePermission.viewPay) || f.may(WorkspacePermission.managePay))
    : f.isOwner || f.isSelf;
