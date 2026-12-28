// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A save that names what its form showed is refused when somebody else changed one of these values in between. The
// refusal then says, value by value, what is stored now.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// One value of a record that is not what the form showed any more.
class MovedValue {
  const MovedValue({
    required this.column,
    required this.now,
    this.seen,
    this.label,
    this.changedAt,
    this.changedBy,
    this.also = const {},
  });

  /// The value [json] names, as the server words it; [seen] is what was sent as shown. Null for an entry without a name.
  static MovedValue? fromJson(Object? json, {Map<String, Object?> seen = const {}}) {
    if (json case {'field': final String column, 'now': final Object? now} when column.isNotEmpty) {
      final entry = JsonReader.of(json.cast<String, Object?>(), context: 'a value changed meanwhile');
      return MovedValue(
        column: column,
        now: now,
        seen: seen[column],
        label: entry.stringOrNull('label'),
        changedAt: DateTime.tryParse(entry.stringOr('changed_at')),
        changedBy: entry.stringOrNull('changed_by'),
        also: switch (json) {
          {'also': final Map<Object?, Object?> also} => also.cast<String, Object?>(),
          _ => const {},
        },
      );
    }
    return null;
  }

  /// The column it is stored in. A newer server may name one this app does not know: it is kept as it came.
  final String column;

  /// What the form showed, as the column stores it.
  final Object? seen;

  /// What is stored now.
  final Object? now;

  /// The words for [now] where it is the id of something with a name; null when there are none.
  final String? label;

  /// When it was changed last; null when that is not known.
  final DateTime? changedAt;

  /// Who changed it; null when that is not known, or not for the reader to see.
  final String? changedBy;

  /// By column, what is stored now of the values that count as one with this one: taken and kept together with it.
  final Map<String, Object?> also;
}
