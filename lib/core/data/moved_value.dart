// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A save that names what its form showed is refused when somebody else changed one of these values in between. The
// refusal then says, value by value, what is stored now.

/// One value of a record that is not what the form showed any more.
class MovedValue {
  const MovedValue({
    required this.column,
    required this.now,
    this.seen,
    this.label,
    this.changedAt,
    this.changedBy,
  });

  /// The value [json] names, as the server words it; [seen] is what was sent as shown. Null for an entry without a name.
  static MovedValue? fromJson(Object? json, {Map<String, Object?> seen = const {}}) {
    if (json is! Map) return null;
    final column = json['field'];
    if (column is! String || column.isEmpty) return null;
    final at = json['changed_at'], by = json['changed_by'], label = json['label'];
    return MovedValue(
      column: column,
      now: json['now'],
      seen: seen[column],
      label: label is String ? label : null,
      changedAt: at is String ? DateTime.tryParse(at) : null,
      changedBy: by is String ? by : null,
    );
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
}
