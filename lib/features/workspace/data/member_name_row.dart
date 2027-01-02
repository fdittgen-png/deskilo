// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The name of a member as the lists of a business write it, read from one row of `member_profiles`.

/// The structured name for whoever may read it, since lists feed documents; else the name the person shows; else, of somebody
/// who has left, the name kept for those who manage the members. Empty when the row carries none.
String memberNameOfRow(Map<String, dynamic> row) {
  final listed = row['purposes'] as List<dynamic>? ?? const <dynamic>[];
  Map<String, dynamic> group(String purpose) => switch (row[purpose]) {
    final Map<dynamic, dynamic> read when listed.contains(purpose) => read.cast<String, dynamic>(),
    _ => const <String, dynamic>{},
  };
  final operational = group('operational');
  final first = (operational['first_name'] as String? ?? '').trim();
  final last = (operational['last_name'] as String? ?? '').trim().toUpperCase();
  final full = [first, last].where((s) => s.isNotEmpty).join(' ');
  if (full.isNotEmpty) return full;
  return (group('community')['display_name'] ?? group('name')['display_name']) as String? ?? '';
}
