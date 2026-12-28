// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A record that is saved value by value: what the form showed and what it holds now, for the values that differ alone. The
// server refuses the save when one of them is no longer what was shown, so two people who change the same record do not undo
// each other.
import 'app_failure.dart';
import 'moved_value.dart';

/// Which columns count as one value: the second of each pair by the first, under whose name both are told.
typedef ValueGroups = Map<String, String>;

/// Under each column who changed it last and when, for a store kept in memory.
typedef ChangeNotes = Map<String, ({DateTime at, String by})>;

/// The values one save changes: under each column what the form showed and what is saved.
class SeenChanges {
  const SeenChanges({required this.seen, required this.changed});

  /// What makes [now] different of [seen], the columns of one of [groups] always together.
  factory SeenChanges.between(Map<String, Object?> seen, Map<String, Object?> now, {ValueGroups groups = const {}}) {
    final differ = {for (final MapEntry(:key, :value) in now.entries) if (_plain(value) != _plain(seen[key])) groups[key] ?? key};
    final columns = [for (final column in now.keys) if (differ.contains(groups[column] ?? column)) column];
    return SeenChanges(
      seen: {for (final column in columns) column: seen[column]},
      changed: {for (final column in columns) column: now[column]},
    );
  }

  final Map<String, Object?> seen;
  final Map<String, Object?> changed;

  /// Nothing was changed: there is nothing to save.
  bool get isEmpty => changed.isEmpty;

  /// Refuses the save ([ValuesChangedMeanwhile]) over [held], what a store kept in memory has now, when one of its values moved: as
  /// the server does it. [notes] say who changed which of them, [labels] what an id is called.
  void refuseMoved(
    Map<String, Object?> held, {
    required Object? Function(String column, Object? value) compared,
    ValueGroups groups = const {},
    ChangeNotes notes = const {},
    Map<String, String?> labels = const {},
  }) {
    final moved = [
      for (final column in movedIn(held, compared: compared, groups: groups))
        MovedValue(
          column: column,
          seen: seen[column],
          now: held[column],
          label: labels[column],
          changedAt: notes[column]?.at,
          changedBy: notes[column]?.by,
          also: {for (final MapEntry(key: second, value: first) in groups.entries) if (first == column) second: held[second]},
        ),
    ];
    if (moved.isNotEmpty) throw ValuesChangedMeanwhile(moved);
  }

  /// The columns of [held], what a store kept in memory has now, that moved since they were seen and are not what is being
  /// saved either. [compared] writes a value as its column holds it.
  List<String> movedIn(
    Map<String, Object?> held, {
    required Object? Function(String column, Object? value) compared,
    ValueGroups groups = const {},
  }) {
    bool differs(Map<String, Object?> values, String column) => compared(column, values[column]) != compared(column, held[column]);
    Iterable<String> group(String first) => changed.keys.where((c) => (groups[c] ?? c) == first);
    return [
      for (final first in {for (final column in changed.keys) groups[column] ?? column})
        if (group(first).any((c) => differs(seen, c)) && group(first).any((c) => differs(changed, c))) first,
    ];
  }

  /// Empty text and no value are the same, and so are spaces around a text.
  static Object? _plain(Object? value) => switch (value) {
    final String text when text.trim().isEmpty => null,
    final String text => text.trim(),
    _ => value,
  };
}

/// Somebody else changed a value since the form showed it; nothing was saved.
class ValuesChangedMeanwhile implements TypedRefusal {
  const ValuesChangedMeanwhile(this.values);

  /// The refusal in the [detail] of the server's answer to a save that named [seen]; null when it says something else.
  static ValuesChangedMeanwhile? fromDetail(Object? detail, {required Map<String, Object?> seen}) {
    final values = valuesOf(detail, seen: seen);
    return values == null ? null : ValuesChangedMeanwhile(values);
  }

  /// The values [detail] names as changed meanwhile; null when it says something else.
  static List<MovedValue>? valuesOf(Object? detail, {required Map<String, Object?> seen}) => switch (detail) {
    {'reason': 'changed_meanwhile', 'fields': final List<Object?> fields} => [
      for (final field in fields) ?MovedValue.fromJson(field, seen: seen),
    ],
    _ => null,
  };

  /// The values that moved, in the order of the form.
  final List<MovedValue> values;

  @override
  String toString() => '$runtimeType(${values.map((v) => v.column).join(', ')})';
}
