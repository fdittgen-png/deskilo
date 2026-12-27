// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The members of a business without those joined into another record. Every list, search, picker and count takes the
// members, so the joined ones are left out once, here; what names an old document asks for them.
import 'dart:collection';

import '../../../core/parties/joined_records.dart';
import 'member.dart';

/// The records that stand for themselves, with the [joined] ones kept beside them.
final class OwnRecords extends UnmodifiableListView<Member> {
  OwnRecords(super.source, this.joined);

  final List<Member> joined;
}

/// [all] without the records joined into another; the same list when there is none.
List<Member> ownRecordsOf(List<Member> all) {
  if (!all.any((m) => m.joinedInto != null)) return all;
  return OwnRecords(
    [for (final m in all) if (m.joinedInto == null) m],
    [for (final m in all) if (m.joinedInto != null) m],
  );
}

/// What the members of a business know of the joined records.
extension JoinedBeside on List<Member> {
  /// Every record, the joined ones last: for the name and the address on a document of before, never for a choice.
  List<Member> get withJoined => switch (this) {
    OwnRecords(:final joined) => [...this, ...joined],
    _ => this,
  };

  /// Which record was joined into which.
  JoinedRecords get joinedRecords => JoinedRecords({
    for (final m in withJoined)
      m.id: ?m.joinedInto,
  });
}
