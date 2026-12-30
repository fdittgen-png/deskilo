// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rule of each action on a member, asked without a screen: the rights that open it, the states of a member that
// close it, and what each surface leaves out on the viewer's own record.
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/member_actions.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter_test/flutter_test.dart';

/// A member of the business; an ordinary active one unless told otherwise.
Member _member({
  String id = 'm',
  MemberStatus status = MemberStatus.active,
  bool admin = false,
  bool kiosk = false,
  bool owner = false,
  String userId = 'u',
  CoOwnerStatus coOwner = CoOwnerStatus.none,
}) => Member(
  id: id,
  workspaceId: 'w',
  userId: userId,
  isAdmin: admin,
  isOwner: owner,
  status: status,
  isKiosk: kiosk,
  coOwner: coOwner,
);

final _owner = _member(id: 'me', owner: true, admin: true);
final _admin = _member(id: 'me', admin: true);
final _plain = _member(id: 'me');

/// The facts of [me] with [rights] looking at [member]; every switch is on but those of [off].
MemberActionFacts _facts(
  Member member, {
  Member? me,
  Set<WorkspacePermission> rights = const {},
  Set<WorkspaceFeature> off = const {},
}) => MemberActionFacts(
  member: member,
  me: me ?? _plain,
  rights: rights,
  features: {...WorkspaceFeature.values}.difference(off),
);

/// Whether the sheet offers [action] on [facts].
bool _offers(MemberAction action, MemberActionFacts facts) =>
    memberActionsOn(MemberActionSurface.sheet, facts).contains(action);

void main() {
  test('one right opens its actions to a member who administers nothing', () {
    const opened = <WorkspacePermission, Set<MemberAction>>{
      WorkspacePermission.manageMembers: {MemberAction.subscription, MemberAction.pauseOrReactivate},
      WorkspacePermission.manageServices: {MemberAction.service},
      WorkspacePermission.manageReservations: {
        MemberAction.reservationLimit,
        MemberAction.simultaneousLimit,
        MemberAction.levelPermission,
      },
      WorkspacePermission.operateKiosk: {MemberAction.badges, MemberAction.kioskToggle},
      WorkspacePermission.manageRoles: {MemberAction.addRole},
      WorkspacePermission.viewFinances: {MemberAction.agreement},
      WorkspacePermission.issueInvoices: {MemberAction.agreement},
      WorkspacePermission.viewNegotiations: {MemberAction.negotiation},
      WorkspacePermission.manageNegotiations: {MemberAction.negotiation},
    };
    for (final MapEntry(key: right, value: actions) in opened.entries) {
      for (final surface in MemberActionSurface.values) {
        expect(
          memberActionsOn(surface, _facts(_member(), rights: {right})).toSet(),
          {MemberAction.message, ...actions},
          reason: '${right.name} on the ${surface.name}',
        );
      }
    }
  });

  test('an administrator is not taken for somebody who holds the rights', () {
    expect(memberActionsOn(MemberActionSurface.page, _facts(_member(), me: _admin)).toSet(), {
      MemberAction.message,
      MemberAction.service,
      MemberAction.reservationLimit,
      MemberAction.simultaneousLimit,
      MemberAction.levelPermission,
    });
  });

  test('who is only a customer is offered no action of a member, whoever looks', () {
    final customer = _member(status: MemberStatus.customer, userId: '');
    for (final surface in MemberActionSurface.values) {
      for (final me in [_owner, _admin, _plain]) {
        expect(memberActionsOn(surface, _facts(customer, me: me, rights: WorkspacePermission.values.toSet())), isEmpty);
      }
    }
  });

  test('a join is decided by who administers, never by oneself', () {
    final pending = _member(status: MemberStatus.pending);
    const decision = [MemberAction.approveJoin, MemberAction.rejectJoin];
    for (final surface in MemberActionSurface.values) {
      expect(memberActionsOn(surface, _facts(pending, me: _admin)), decision);
      expect(memberActionsOn(surface, _facts(pending, rights: {WorkspacePermission.manageMembers})), [MemberAction.subscription]);
      expect(
        memberActionsOn(surface, _facts(pending, me: _owner, rights: {WorkspacePermission.manageMembers})),
        isNot(contains(MemberAction.pauseOrReactivate)),
        reason: 'the join decision lets them in, for an owner too',
      );
      expect(memberActionsOn(surface, _facts(pending, me: pending)), isEmpty);
    }
  });

  test('a viewer who is not read yet is offered nothing but to write', () {
    final facts = MemberActionFacts(member: _member(), me: null, rights: const {}, features: {...WorkspaceFeature.values});
    expect(memberActionsOn(MemberActionSurface.page, facts), [MemberAction.message]);
  });

  test('a viewer whose own membership is paused administers nothing', () {
    final paused = _owner.copyWith(status: MemberStatus.paused);
    expect(memberActionsOn(MemberActionSurface.sheet, _facts(_member(), me: paused)), [MemberAction.message]);
  });

  test("on one's own record each surface leaves out what it means to", () {
    Set<MemberAction> own(MemberActionSurface surface, Set<WorkspacePermission> rights) =>
        memberActionsOn(surface, _facts(_plain, rights: rights)).toSet();
    expect(own(MemberActionSurface.sheet, const {}), {MemberAction.agreement, MemberAction.service});
    expect(own(MemberActionSurface.page, const {}), isEmpty);
    expect(own(MemberActionSurface.page, {WorkspacePermission.manageServices}), {MemberAction.service});
    expect(own(MemberActionSurface.page, {WorkspacePermission.viewFinances}), {MemberAction.agreement});
    expect(
      own(MemberActionSurface.page, {WorkspacePermission.operateKiosk}),
      {MemberAction.badges, MemberAction.kioskToggle},
    );
    expect(own(MemberActionSurface.sheet, {WorkspacePermission.operateKiosk}), isNot(contains(MemberAction.kioskToggle)));
  });

  test('a passive co-owner is no owner yet, and can be made one', () {
    final passive = _member(id: 'me', coOwner: CoOwnerStatus.passive);
    expect(_offers(MemberAction.subscription, _facts(_member(), me: passive)), isFalse);
    expect(
      _offers(MemberAction.coOwnerActivate, _facts(_member(coOwner: CoOwnerStatus.passive), me: _owner)),
      isTrue,
    );
  });

  test('an owner is neither paused nor made a terminal, whoever looks', () {
    final owner = _member(owner: true, admin: true);
    for (final surface in MemberActionSurface.values) {
      for (final viewer in [_owner, _admin, _plain]) {
        final offered = memberActionsOn(surface, _facts(owner, me: viewer, rights: {...WorkspacePermission.values}));
        expect(offered, contains(MemberAction.subscription));
        expect(offered, isNot(contains(MemberAction.pauseOrReactivate)));
        expect(offered, isNot(contains(MemberAction.kioskToggle)));
      }
    }
  });

  test('a co-owner is no terminal, active or only named, neither made one nor taken back by others', () {
    const rights = {WorkspacePermission.operateKiosk};
    for (final surface in MemberActionSurface.values) {
      for (final status in [CoOwnerStatus.passive, CoOwnerStatus.active]) {
        for (final kiosk in [false, true]) {
          final facts = _facts(_member(coOwner: status, kiosk: kiosk), rights: rights);
          expect(memberActionsOn(surface, facts), isNot(contains(MemberAction.kioskToggle)), reason: '$status $kiosk');
        }
      }
    }
  });

  test('a pause and a subscription ask for the right to manage members, the overage for an owner', () {
    const asked = {MemberAction.subscription, MemberAction.pauseOrReactivate};
    const manages = {WorkspacePermission.manageMembers};
    Set<MemberAction> of(Member me, Set<WorkspacePermission> rights) =>
        memberActionsOn(MemberActionSurface.page, _facts(_member(), me: me, rights: rights)).toSet();
    expect(of(_plain, manages), containsAll(asked));
    expect(of(_plain, manages), isNot(contains(MemberAction.overage)));
    expect(of(_admin, manages), containsAll(asked));
    expect(of(_admin, const {}).intersection(asked), isEmpty);
    expect(of(_owner, manages), containsAll({...asked, MemberAction.overage}));
  });

  test('a terminal is taken back with its switch off, and none is made', () {
    const rights = {WorkspacePermission.operateKiosk};
    const off = {WorkspaceFeature.kioskMode};
    expect(_offers(MemberAction.kioskToggle, _facts(_member(kiosk: true), rights: rights, off: off)), isTrue);
    expect(_offers(MemberAction.kioskToggle, _facts(_member(), rights: rights, off: off)), isFalse);
  });

  test('the employment row: with dated terms for who reads a part of it, without them for owners and oneself', () {
    const off = {WorkspaceFeature.employees};
    expect(offersEmploymentRow(_facts(_member(), rights: {WorkspacePermission.viewPay})), isTrue);
    expect(offersEmploymentRow(_facts(_member(), me: _admin)), isFalse);
    expect(offersEmploymentRow(_facts(_member(kiosk: true), me: _owner)), isFalse);
    expect(offersEmploymentRow(_facts(_member(), me: _owner, off: off)), isTrue);
    expect(offersEmploymentRow(_facts(_plain, off: off)), isTrue);
    expect(offersEmploymentRow(_facts(_member(), rights: {WorkspacePermission.viewPay}, off: off)), isFalse);
  });
}
