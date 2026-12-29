// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the entry of a change of a role's rights holds. Older entries name one right and which way it went, or only the list
// after the change; newer ones name what was added and what was taken away.

/// Whose rights an entry says were changed: a role every business has, one the business defined, or one this app does not know.
enum ChangedRole { coOwner, admin, member, own, unknown }

/// A change of what one role may do, as its entry keeps it.
class RoleRightsChange {
  const RoleRightsChange({
    required this.role,
    required this.own,
    this.names,
    this.isNew = false,
    this.added = const [],
    this.removed = const [],
    this.putInUse = false,
    this.putAside = false,
  });

  /// The key of the role.
  final String role;

  /// Whether it is a role the business defined itself, whose name the entry holds.
  final bool own;

  /// Which of the roles it is, for the page that names it.
  ChangedRole get kind => own
      ? ChangedRole.own
      : switch (role) {
          'co_owner' => ChangedRole.coOwner,
          'admin' => ChangedRole.admin,
          'member' => ChangedRole.member,
          _ => ChangedRole.unknown,
        };

  /// The names of such a role by language, as the entry holds them.
  final Object? names;

  /// Whether the role was defined with this change.
  final bool isNew;

  /// The rights it got and the rights it lost, by the names of the server.
  final List<String> added;
  final List<String> removed;

  /// Whether the change took the role into use again, or put it aside.
  final bool putInUse;
  final bool putAside;

  /// The change [payload] holds; null where it names no role or does not say what changed.
  static RoleRightsChange? fromPayload(Map<String, Object?> payload) {
    final own = payload['role_key'] is String;
    final role = own ? payload['role_key'] : payload['role'];
    if (role is! String || role.isEmpty) return null;
    final moved = _moved(payload);
    if (moved == null) return null;
    final was = payload['active_before'];
    final isActive = payload['active_after'];
    return RoleRightsChange(
      role: role,
      own: own,
      names: payload['role_names'],
      isNew: own && payload['before'] == null,
      added: moved.added,
      removed: moved.removed,
      putInUse: was == false && isActive == true,
      putAside: was != false && own && isActive == false,
    );
  }

  /// What [payload] says came and went, by whichever of its forms it has; null where nobody can say.
  static ({List<String> added, List<String> removed})? _moved(Map<String, Object?> payload) {
    final added = _list(payload['added']);
    final removed = _list(payload['removed']);
    if (added != null || removed != null) return (added: added ?? const [], removed: removed ?? const []);
    if (payload['permission'] case final String right) {
      return payload['enabled'] == true ? (added: [right], removed: const []) : (added: const [], removed: [right]);
    }
    final before = _list(payload['before']);
    final after = _list(payload['after']);
    // without the list before it, nobody can say what changed
    if (before == null || after == null) return null;
    return (added: _beyond(after, before), removed: _beyond(before, after));
  }

  /// What [these] hold and [those] do not.
  static List<String> _beyond(List<String> these, List<String> those) => [for (final r in these) if (!those.contains(r)) r];

  /// The names in [raw], or null when it is no list.
  static List<String>? _list(Object? raw) => raw is List ? [for (final r in raw) if (r is String) r] : null;
}
