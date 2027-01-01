// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whom a counter sale is made to, as the till chooses and names them. Pure Dart.

/// The customer a counter sale is made to: one of the business's people, by id and the name the till shows.
class TillCustomer {
  const TillCustomer({required this.id, required this.name, this.offered = true, this.wasMember});

  final String id;
  final String name;

  /// Whether a new sale can name them. Who left and is no customer is only named on the receipts they already have.
  final bool offered;

  /// Until when somebody who left was a member; null for anybody else.
  final ({DateTime? until})? wasMember;

  /// Whether they may be sold a pass: somebody who left can book nothing with one.
  bool get mayHoldPass => wasMember == null;

  @override
  bool operator ==(Object other) => other is TillCustomer && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
}
