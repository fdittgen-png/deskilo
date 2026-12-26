// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #914 — who may administer one managed profile.
//
// An admin-managed profile holds a real person's identity before that
// person has an account. Until now ANY admin of the workspace could
// read it, edit it and hand it over; for a space where several people
// hold the role, that is more exposure than the person agreed to.
//
// The rule names ROLES, PEOPLE, or both. Empty is the rule nobody has
// narrowed — owner and admin, exactly what #887 shipped — so nothing
// changes until someone narrows it. `can_manage_managed_profile` (0161)
// is the same rule in SQL and is what actually decides; this mirror
// exists so the app can show and edit it, never so it can grant.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'member.dart';

class ManagedAccess {
  const ManagedAccess({
    this.roles = const {},
    this.memberIds = const {},
    this.narrowed = false,
  });

  /// `owner` and/or `admin`. Meaningless while [narrowed] is false.
  final Set<String> roles;

  /// Members named individually, whatever their role.
  final Set<String> memberIds;

  /// Whether anyone has stated a rule at all. False = the default.
  final bool narrowed;

  static const String roleOwner = 'owner';
  static const String roleAdmin = 'admin';

  /// The default rule, in words: every owner and every admin.
  static const ManagedAccess unnarrowed = ManagedAccess();

  bool get isDefault => !narrowed;

  bool hasRole(String role) => narrowed
      ? roles.contains(role)
      : (role == roleOwner || role == roleAdmin);

  /// Whether [reader] may keep the profile this rule belongs to: an active member who has one of its roles, or whom it
  /// names. The server decides (`can_manage_managed_profile`); this mirror only says whether a page offers the profile, so
  /// that nobody has to read it, which the server writes down, to find that out.
  bool allows(Member reader) =>
      reader.status == MemberStatus.active &&
      ((hasRole(roleOwner) && reader.actsAsOwner) ||
          (hasRole(roleAdmin) && reader.isAdmin) ||
          memberIds.contains(reader.id));

  ManagedAccess withRole(String role, {required bool on}) => ManagedAccess(
        roles: {
          ...narrowed ? roles : const {roleOwner, roleAdmin},
          if (on) role,
        }..removeWhere((r) => !on && r == role),
        memberIds: memberIds,
        narrowed: true,
      );

  ManagedAccess withMember(String memberId, {required bool on}) => ManagedAccess(
        roles: narrowed ? roles : const {roleOwner, roleAdmin},
        memberIds: {...memberIds, if (on) memberId}
          ..removeWhere((m) => !on && m == memberId),
        narrowed: true,
      );

  /// Back to "every owner and every admin".
  ManagedAccess get reset => ManagedAccess.unnarrowed;

  factory ManagedAccess.fromJson(Map<String, dynamic> json) {
    final r = JsonReader(json, context: 'managed_access');
    final roles = r.json['roles'];
    final members = r.json['members'];
    return ManagedAccess(
      // people named without a word about the roles leave the roles as they were: the server reads it so
      roles: roles is! List && members is List
          ? const {roleOwner, roleAdmin}
          : {for (final role in r.listOrAbsent('roles')) '$role'},
      memberIds: {for (final m in r.listOrAbsent('members')) '$m'},
      // A rule exists the moment either key is present: an EMPTY roles
      // list is a statement ("no role, only these people"), not silence.
      narrowed: roles is List || members is List,
    );
  }

  Map<String, dynamic> toJson() => narrowed
      ? {'roles': roles.toList()..sort(), 'members': memberIds.toList()..sort()}
      : const <String, dynamic>{};

  @override
  bool operator ==(Object other) =>
      other is ManagedAccess &&
      other.narrowed == narrowed &&
      _same(other.roles, roles) &&
      _same(other.memberIds, memberIds);

  @override
  int get hashCode => Object.hash(
        narrowed,
        Object.hashAllUnordered(roles),
        Object.hashAllUnordered(memberIds),
      );

  static bool _same(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);
}
