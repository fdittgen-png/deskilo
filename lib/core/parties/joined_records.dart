// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which records are one person or company. Two records of one can be joined: one stays, the other keeps its number and its
// documents and names the first. Whoever adds up or lists what somebody has asks here for all the ids.
import 'package:flutter/foundation.dart';

/// The joined records of one business: [into] names, for each of them, the record it went into. Two answers with the same
/// joinings are equal, so that nothing is read again because the members were.
@immutable
class JoinedRecords {
  const JoinedRecords(this.into);

  /// No record is joined.
  static const none = JoinedRecords({});

  final Map<String, String> into;

  /// Whether [id] went into another record.
  bool isJoined(String id) => into.containsKey(id);

  /// The record that stands for [id]: [id] itself, or the end of the chain it was joined into.
  String keptOf(String id) {
    final seen = <String>{};
    var at = id;
    // the server allows no circle; one read halfway through a change must not hold the app
    while (seen.add(at)) {
      at = into[at] ?? at;
    }
    return at;
  }

  /// The record [id] went into in the end; null when it stands for itself.
  String? intoOf(String id) => isJoined(id) ? keptOf(id) : null;

  /// [id] and every record that was joined into it, over any number of steps.
  Set<String> recordsOf(String id) {
    final all = {id};
    for (var before = 0; before < all.length;) {
      before = all.length;
      all.addAll([
        for (final MapEntry(key: goes, value: stays) in into.entries)
          if (all.contains(stays)) goes,
      ]);
    }
    return all;
  }

  /// These joinings and those of [others] that are not among them.
  JoinedRecords withAlso(JoinedRecords others) => others.into.isEmpty ? this : JoinedRecords({...others.into, ...into});

  @override
  bool operator ==(Object other) => other is JoinedRecords && mapEquals(into, other.into);

  @override
  int get hashCode => Object.hashAllUnordered(into.keys);
}
