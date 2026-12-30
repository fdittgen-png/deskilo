// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The members of a business: without those joined into another record, and without who is only a customer. Every list,
// search, picker and count takes the members, so both are left out once, here; what names an old document asks for the
// joined ones, and what a customer is billed by asks for the customers.
import 'dart:collection';

import '../../../core/parties/joined_records.dart';
import 'member.dart';

/// The members who stand for themselves, with the [joined] records and those who are only [customers] kept beside them.
final class OwnRecords extends UnmodifiableListView<Member> {
  OwnRecords(super.source, this.joined, [this.customers = const []]);

  /// The records joined into another, of members and of customers.
  final List<Member> joined;

  /// The records of those who are only a customer, for whoever may read them.
  final List<Member> customers;
}

/// [all] without the records joined into another and without who is only a customer; the same list when there is neither.
List<Member> ownRecordsOf(List<Member> all) {
  if (!all.any((m) => m.joinedInto != null || m.isOnlyCustomer)) return all;
  return OwnRecords(
    [for (final m in all) if (m.joinedInto == null && !m.isOnlyCustomer) m],
    [for (final m in all) if (m.joinedInto != null) m],
    [for (final m in all) if (m.joinedInto == null && m.isOnlyCustomer) m],
  );
}

/// What the members of a business know of the records beside them.
extension JoinedBeside on List<Member> {
  /// Those who are only a customer: none for whoever may not read the customers.
  List<Member> get onlyCustomers => switch (this) {
    OwnRecords(:final customers) => customers,
    _ => const [],
  };

  /// The members, then those who are only a customer: to look one record up by its id, never for a choice or a number of
  /// people.
  List<Member> get withCustomers => switch (this) {
    OwnRecords(customers: [_, ...]) => [...this, ...onlyCustomers],
    _ => this,
  };

  /// Every record, the joined ones last: for the name and the address on a document of before, never for a choice.
  List<Member> get withJoined => switch (this) {
    OwnRecords(:final joined) => [...withCustomers, ...joined],
    _ => this,
  };

  /// Which record was joined into which.
  JoinedRecords get joinedRecords => JoinedRecords({
    for (final m in withJoined)
      m.id: ?m.joinedInto,
  });
}
