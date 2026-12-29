// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo follows the server around a change of a role: only what one holds can be handed on, each change leaves one entry, and
// where a second person is asked nothing moves until they agree, which is refused once the change can no longer be made.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/decision_effects.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/event_visibility.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/core/demo/data/workspace_roles_repository.dart';
import 'package:deskilo/core/validation/pending_validation.dart';
import 'package:deskilo/features/events/domain/validation_policy.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/domain/workspace_role.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

void main() {
  late FakeEventRepository events;
  late FakeWorkspaceRepository space;
  late FakeWorkspaceRoles roles;
  late String owner;
  late String actor;

  /// The person signed in: the owner, or the second one, an administrator who manages the roles and holds the stock.
  setUp(() {
    space = FakeWorkspaceRepository.withWorkspace();
    owner = space.myMember.id;
    actor = owner;
    space.workspaces[0] = space.workspaces[0].copyWith(rolePermissions: {
      'admin': ['manageRoles', 'viewStock'],
      'member': ['viewFinances'],
    });
    space.otherMembers.add(space.myMember.copyWith(id: 'second', isOwner: false, isAdmin: true));
    events = FakeEventRepository(actor: () => actor);
    roles = FakeWorkspaceRoles();
    wireEventPeople(events, space, roles, 'ws-1', () => actor);
    wireDecisionEffects(
      events,
      reservations: FakeReservationRepository(),
      workspaces: space,
      money: DemoMoney(),
      now: events.now,
    );
  });

  /// The second person signs in; the Demo's own member stays the reader of the repository.
  void second() {
    actor = 'second';
    final me = space.myMember;
    space.myMember = space.otherMembers.removeLast();
    space.otherMembers.add(me);
  }

  /// The owner signs in again.
  void first() {
    actor = owner;
    final me = space.myMember;
    space.myMember = space.otherMembers.removeLast();
    space.otherMembers.add(me);
  }

  /// From now on a change of a role waits for a second person.
  void ask() => events.policies.add(const ValidationPolicy(
    id: 'p1',
    workspaceId: 'ws-1',
    eventType: 'matrix_change',
    requiredCount: 1,
    adminsMayValidate: true,
    eligibleAdminIds: [],
    ownerRequired: false,
    ownerMaySelfValidate: true,
  ));

  Object? member() => space.workspaces[0].rolePermissions['member'];
  Matcher refused(String code, String reason) => throwsA(isA<PostgrestException>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.details, 'details', contains(reason)));
  WorkspaceRole desk(Set<WorkspacePermission> rights, {bool active = true, String name = 'Desk'}) =>
      WorkspaceRole(id: '', key: 'desk', names: {'en': name}, permissions: rights, active: active);

  test('somebody who is no owner hands on what they hold, and takes away anything', () async {
    second();
    expect(await roles.fetchRightsIMayGive('ws-1'), {WorkspacePermission.viewStock});
    await space.setRolePermission('ws-1', 'member', 'viewStock', enabled: true);
    await expectLater(space.setRolePermission('ws-1', 'member', 'issueInvoices', enabled: true), refused(DkCode.dkn01, 'rights_not_handed_on'));
    await expectLater(space.setRolePermissions('ws-1', 'member', ['manageRoles']), refused(DkCode.dkn01, 'rights_not_handed_on'));
    expect(member(), ['viewFinances', 'viewStock']);
    await space.setRolePermission('ws-1', 'member', 'viewFinances', enabled: false);
    await expectLater(space.setRolePermission('ws-1', 'member', 'viewFinances', enabled: true), refused(DkCode.dkn01, 'rights_not_handed_on'));
    expect(member(), ['viewStock']);
    expect(events.events.map((e) => [e.payload['added'], e.payload['removed']]), [
      [['viewStock'], <String>[]],
      [<String>[], ['viewFinances']],
    ]);
  });

  test('each change of a role of the business leaves one entry, a new name none', () async {
    await roles.setRole('ws-1', desk({WorkspacePermission.viewStock}));
    await roles.setRole('ws-1', desk({WorkspacePermission.viewStock}, name: 'Front desk'));
    await roles.setRole('ws-1', desk({WorkspacePermission.viewFinances}));
    await roles.setRole('ws-1', desk({WorkspacePermission.viewFinances}, active: false));
    expect(events.events, hasLength(3));
    expect(events.events.map((e) => e.status).toSet(), {EventStatus.applied});
    expect(events.events[0].payload, containsPair('before', null));
    expect(events.events[1].payload, allOf(containsPair('added', ['viewFinances']), containsPair('removed', ['viewStock'])));
    expect(events.events[2].payload, allOf(containsPair('active_before', true), containsPair('active_after', false)));
  });

  test('where a second person is asked nothing moves until they agree', () async {
    await roles.setRole('ws-1', desk({WorkspacePermission.viewStock}));
    ask();
    await expectLater(space.setRolePermission('ws-1', 'member', 'viewStock', enabled: true), throwsA(isA<PendingValidationException>()));
    await expectLater(roles.setRole('ws-1', desk({WorkspacePermission.viewFinances}, name: 'Front desk')), throwsA(isA<PendingValidationException>()));
    // asked again it stays one request
    await expectLater(roles.setRole('ws-1', desk({WorkspacePermission.viewFinances}, name: 'Front desk')), throwsA(isA<PendingValidationException>()));
    expect(member(), ['viewFinances']);
    expect(roles.roles.single.permissions, {WorkspacePermission.viewStock});
    expect(roles.roles.single.names, {'en': 'Front desk'});
    final waiting = events.events.where((e) => e.isPending).toList();
    expect(waiting, hasLength(2));
    for (final e in waiting) {
      await events.respond(e.id, accept: true);
    }
    expect(member(), ['viewFinances', 'viewStock']);
    expect(roles.roles.single.permissions, {WorkspacePermission.viewFinances});
  });

  test('a yes is refused once the role changed or the person may no longer give it', () async {
    await roles.setRole('ws-1', desk({WorkspacePermission.viewStock}));
    ask();
    await expectLater(roles.setRole('ws-1', desk({WorkspacePermission.viewFinances})), throwsA(isA<PendingValidationException>()));
    final change = events.events.last.id;
    roles.keep(desk({WorkspacePermission.manageMembers}));
    await expectLater(events.respond(change, accept: true), refused(DkCode.dk409, 'role_changed'));
    expect(roles.roles.single.permissions, {WorkspacePermission.manageMembers});

    second();
    await expectLater(space.setRolePermission('ws-1', 'member', 'viewStock', enabled: true), throwsA(isA<PendingValidationException>()));
    final asked = events.events.last.id;
    first();
    space.keepRights('ws-1', 'admin', ['manageRoles']);
    await expectLater(events.respond(asked, accept: true), refused(DkCode.dk409, 'asker_may_no_longer'));
    expect(member(), ['viewFinances']);
    expect(events.events.last.isPending, isTrue);
  });
}
