// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server does around a change of a role's rights, for one space of the Demo: only what one holds can be handed on, each
// change leaves an entry, and a business that asks a second person first holds the change back until somebody agrees. Asked again
// then, for whoever asked, by the role as it is by then.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/events/domain/workspace_event.dart';
import '../../../features/workspace/domain/member.dart';
import '../../../features/workspace/domain/workspace.dart';
import '../../../features/workspace/domain/workspace_permission.dart';
import '../../../features/workspace/domain/workspace_role.dart';
import '../../codes/dk_code.dart';
import '../../validation/pending_validation.dart';
import 'event_repository.dart';
import 'workspace_repository.dart';
import 'workspace_roles_repository.dart';

/// The changes of the roles of the space [workspaceId], made by [actor], the signed-in member.
class DemoRoleChanges {
  DemoRoleChanges({
    required this.events,
    required this.space,
    required this.roles,
    required this.workspaceId,
    required this.actor,
  });

  final FakeEventRepository events;
  final FakeWorkspaceRepository space;
  final FakeWorkspaceRoles roles;
  final String workspaceId;
  final String Function() actor;
  int _next = 1;

  Workspace? get _workspace => space.workspaces.where((w) => w.id == workspaceId).firstOrNull;

  /// The rights [memberId] may give a role: all as an owner or an active co-owner, else what they hold, never managing the roles
  /// itself, and none without that right.
  Set<WorkspacePermission> mayGive(String memberId) {
    final member = space.memberOf(memberId);
    if (member?.actsAsOwner ?? false) return WorkspacePermission.values.toSet();
    final held = effectivePermissions(member, _workspace, custom: roles.grantedTo(memberId));
    return held.contains(WorkspacePermission.manageRoles)
        ? held.difference(const {WorkspacePermission.manageRoles})
        : const {};
  }

  /// Refuses [added] where [giver] may not hand it on; [agreed] when a second person is agreeing to it.
  void _require(String giver, Iterable<String> added, {bool agreed = false}) {
    final names = {for (final p in mayGive(giver)) p.wireName};
    if (added.every(names.contains)) return;
    throw agreed
        ? _refused('asker_may_no_longer')
        : const PostgrestException(
            message: 'only what one holds can be handed on',
            code: DkCode.dkn01,
            details: '{"reason": "rights_not_handed_on"}',
          );
  }

  /// The refusal of a yes to a change that can no longer be made, for [reason].
  static PostgrestException _refused(String reason) => PostgrestException(
    message: 'this change of a role can no longer be made',
    code: DkCode.dk409,
    details: '{"reason": "$reason"}',
  );

  /// Whether the business asks a second person before a role changes.
  bool get _waits => events.policies.any((p) => p.eventType == EventType.matrixChange.dbName);

  /// Files the change [payload]; when it waits, throws what the caller answers with. The same request twice stays one.
  void _file(Map<String, Object?> payload) {
    if (_waits) {
      for (final e in events.events) {
        if (e.isPending && e.type == EventType.matrixChange && e.actorMemberId == actor() && _same(e.payload, payload)) {
          throw PendingValidationException(e.id);
        }
      }
    }
    final at = events.now();
    final event = WorkspaceEvent(
      id: 'role-rights-$workspaceId-${_next++}',
      workspaceId: workspaceId,
      type: EventType.matrixChange,
      action: EventAction.submitted,
      actorMemberId: actor(),
      subjectMemberId: actor(),
      payload: payload,
      status: _waits ? EventStatus.pending : EventStatus.applied,
      createdAt: at,
      decidedAt: _waits ? null : at,
    );
    events.events.add(event);
    if (_waits) throw PendingValidationException(event.id);
  }

  /// Whether two changes ask the same of the same role.
  static bool _same(Map<String, Object?> a, Map<String, Object?> b) => const [
    'role',
    'role_key',
    'permission',
    'enabled',
    'after',
    'active_after',
  ].every((k) => '${a[k]}' == '${b[k]}');

  /// Asks for the rights [after] of the base role [role], which holds [now]; [permission] when one switch was turned. Returns when
  /// they may be kept.
  void baseRole(String role, {required List<String> now, required List<String> after, String? permission}) {
    final added = _beyond(after, now);
    final removed = _beyond(now, after);
    if (added.isEmpty && removed.isEmpty) return;
    _require(actor(), added);
    _file({
      'role': role,
      'before': _sorted(now),
      'added': added,
      'removed': removed,
      if (permission != null) ...{'permission': permission, 'enabled': added.isNotEmpty} else 'after': _sorted(after),
    });
  }

  /// Asks for [next], a role of the business that was [now] before, or null when it is new. Returns when it may be kept.
  void ownRole(WorkspaceRole? now, WorkspaceRole next) {
    if (!(space.memberOf(actor())?.actsAsOwner ?? false)) {
      throw const PostgrestException(message: 'only an owner may define roles', code: DkCode.dkn01);
    }
    final before = _wire(now?.permissions);
    final after = _wire(next.permissions);
    final added = _beyond(after, before);
    final removed = _beyond(before, after);
    if (added.isEmpty && removed.isEmpty && (now == null || now.active == next.active)) return;
    _require(actor(), next.active && now?.active == false ? after : added);
    _file({
      'role': next.key,
      'role_key': next.key,
      'role_id': next.id,
      'role_names': next.names,
      'added': added,
      'removed': removed,
      'before': now == null ? null : before,
      'after': after,
      'active_before': now?.active,
      'active_after': next.active,
      'holders': [
        for (final id in roles.assignments[next.id] ?? const <String>[])
          if (space.memberOf(id)?.status == MemberStatus.active) id,
      ].length,
      if (now == null) 'sort_order': next.sortOrder,
    });
  }

  /// Refuses a yes to [event] when whoever asked may no longer make the change, or the role changed since.
  void beforeAgreed(WorkspaceEvent event) {
    if (event.type != EventType.matrixChange) return;
    final asked = event.payload;
    final after = _strings(asked['after']);
    if (asked['role_key'] case final String key) {
      if (!(space.memberOf(event.actorMemberId)?.actsAsOwner ?? false)) throw _refused('asker_may_no_longer');
      final now = roles.roles.where((r) => r.key == key).firstOrNull;
      if ((now == null) != (asked['before'] == null) ||
          now?.active != asked['active_before'] ||
          (now != null && '${_wire(now.permissions)}' != '${_strings(asked['before'])}')) {
        throw _refused('role_changed');
      }
      final comesBack = now?.active == false && asked['active_after'] == true;
      return _require(event.actorMemberId, comesBack ? after : _beyond(after, _wire(now?.permissions)), agreed: true);
    }
    if (mayGive(event.actorMemberId).isEmpty) throw _refused('asker_may_no_longer');
    final now = _sorted(space.storedRights(workspaceId, '${asked['role']}'));
    if (asked['permission'] case final String right) {
      return _require(event.actorMemberId, [if (asked['enabled'] == true && !now.contains(right)) right], agreed: true);
    }
    if ('$now' != '${_strings(asked['before'])}') throw _refused('role_changed');
    _require(event.actorMemberId, _beyond(after, now), agreed: true);
  }

  /// Makes the change [event] asked for, now that somebody agreed.
  void agreed(WorkspaceEvent event) {
    if (event.type != EventType.matrixChange) return;
    final asked = event.payload;
    if (asked['role_key'] case final String key) {
      final now = roles.roles.where((r) => r.key == key).firstOrNull;
      final names = _strings(asked['after']);
      roles.keep(
        WorkspaceRole(
          id: now?.id ?? '${asked['role_id']}',
          key: key,
          names: now?.names ?? {for (final e in (asked['role_names']! as Map).entries) '${e.key}': '${e.value}'},
          permissions: {for (final p in WorkspacePermission.values) if (names.contains(p.wireName)) p},
          sortOrder: now?.sortOrder ?? asked['sort_order'] as int? ?? 0,
          active: asked['active_after'] == true,
        ),
      );
      return;
    }
    final role = '${asked['role']}';
    final right = asked['permission'];
    space.keepRights(
      workspaceId,
      role,
      right is! String
          ? _strings(asked['after'])
          : _sorted({
              ...space.storedRights(workspaceId, role).where((r) => r != right),
              if (asked['enabled'] == true) right,
            }),
    );
  }

  static List<String> _wire(Set<WorkspacePermission>? rights) => _sorted([for (final p in rights ?? const <WorkspacePermission>{}) p.wireName]);

  static List<String> _strings(Object? list) => list is List ? [for (final r in list) '$r'] : const [];

  static List<String> _sorted(Iterable<String> rights) => rights.toList()..sort();

  /// What [these] hold beyond [those], in order.
  static List<String> _beyond(Iterable<String> these, Iterable<String> those) => _sorted({...these}.difference({...those}));
}
