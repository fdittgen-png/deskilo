// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3855 / #4690 -- the payloads of a party's two notices, read where the row is read: a supplier linked to a member
// (or unlinked), and the roles a member left without their person.

/// Whether a `supplier_party_link` notice says the supplier was linked (else unlinked).
bool supplierPartyLinkedFromJson(Map<String, Object?> payload) => payload['linked'] == true;

/// A teacher a member who left was: the name and the classes still ahead.
typedef TeacherLeft = ({String name, int future});

/// The roles a `member_roles_left` notice names: the teachers, and the supplier records by count only.
final class RolesLeft {
  const RolesLeft(this.teachers, this.suppliers);

  factory RolesLeft.fromJson(Map<String, Object?> payload) => RolesLeft([
    for (final r in (payload['teachers'] as List?) ?? const [])
      if (r is Map) (name: '${r['name'] ?? ''}', future: (r['future'] as num?)?.toInt() ?? 0),
  ], (payload['suppliers'] as num?)?.toInt() ?? 0);

  final List<TeacherLeft> teachers;
  final int suppliers;
}
