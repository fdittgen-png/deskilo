// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3855 / #4690 -- the payloads of a party's two notices, read where the row is read: a supplier linked to a member
// (or unlinked), and the roles a member left without their person.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// Whether a `supplier_party_link` notice says the supplier was linked (else unlinked).
bool supplierPartyLinkedFromJson(Map<String, Object?> payload) => payload['linked'] == true;

/// A teacher a member who left was: the name and the classes still ahead.
typedef TeacherLeft = ({String name, int future});

/// The roles a `member_roles_left` notice names: the teachers, and the supplier records by count only.
final class RolesLeft {
  const RolesLeft(this.teachers, this.suppliers);

  factory RolesLeft.fromJson(Map<String, Object?> payload) {
    final row = JsonReader(payload, context: 'member_roles_left');
    return RolesLeft(
      row.objects('teachers', (t) => (name: t.stringOr('name'), future: t.intOrNull('future') ?? 0)),
      row.intOrNull('suppliers') ?? 0,
    );
  }

  final List<TeacherLeft> teachers;
  final int suppliers;
}
