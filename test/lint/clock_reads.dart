// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a database function asks for the time, and the lists that say whose time it means. The rule on them is
// `clock_reads_sorted_test.dart`; the lists stand beside it in `test/lint/clock_reads/`.
import 'dart:io';

import 'lint_sources.dart';

/// The folder of the lists.
const clockListFolder = 'test/lint/clock_reads';

/// The time of the server, in every way it is written.
final _serverTime = RegExp(
  r'\b(?:now|clock_timestamp|transaction_timestamp|statement_timestamp|timeofday)\s*\(\s*\)'
  r'|\b(?:current_timestamp|current_date|current_time|localtimestamp|localtime)\b'
  r"|'now'\s*::",
  caseSensitive: false,
);

/// The two evidence columns that every table has.
final _systemStamp = RegExp(r'\b(?:created|modified)_datetime\b', caseSensitive: false);

/// The day a row happened by the date of its business, where only a business without a chosen date falls back to the evidence.
final _happened = RegExp(r'\bcoalesce\((\w+)\.happened_at, \1\.created_datetime\)', caseSensitive: false);

/// Comments of either kind.
final _comment = RegExp(r'--[^\n]*|/\*.*?\*/', dotAll: true);

/// The comment that sorts a line by itself; the reason is part of it.
final _realTime = RegExp(r'--\s*real time:\s*\S+', caseSensitive: false);

/// How often [sql] asks the server for the time without saying on that line that real time is meant.
int clockReads(String sql) {
  final open = sql.split('\n').where((line) => !_realTime.hasMatch(line)).join('\n');
  return _serverTime.allMatches(open.replaceAll(_comment, '')).length;
}

/// How often [sql] reads a system stamp, with the same comment as the way to say that evidence is meant.
int stampReads(String sql) {
  final open = sql.split('\n').where((line) => !_realTime.hasMatch(line)).join('\n');
  return _systemStamp.allMatches(open.replaceAll(_comment, '').replaceAll(_happened, '')).length;
}

/// One function on a list: how many of its reads belong to the business and how many stay real, and the branch that
/// moves the first kind to the time of the business (null: nothing is to move).
typedef SortedClock = ({String list, int business, int real, int? branch});

/// Every line of the lists of the functions that ask for the time. A name that stands twice is an error of the lists.
Map<String, SortedClock> sortedClocks({String folder = clockListFolder}) {
  final result = <String, SortedClock>{};
  for (final file in filesWithExtension(folder, '.txt')) {
    final list = file.uri.pathSegments.last.replaceAll('.txt', '');
    if (list == 'system_stamps') continue;
    for (final fields in _rows(file)) {
      final counts = [for (final f in fields.skip(1)) int.parse(f)];
      if (result.containsKey(fields.first)) throw FormatException('${fields.first} stands on two lists');
      result[fields.first] = list == 'real'
          ? (list: list, business: 0, real: counts.single, branch: null)
          : (list: list, business: counts[0], real: counts[1], branch: int.parse(list.split('_').first));
    }
  }
  return result;
}

/// The readers of the system stamps: how often, and the branch that gives them a date of the business (null: evidence).
Map<String, (int, int?)> sortedStamps({String folder = clockListFolder}) => {
      for (final fields in _rows(File('$folder/system_stamps.txt')))
        fields.first: (int.parse(fields[1]), int.tryParse(fields[2])),
    };

/// The lines of a list, cut into their fields, without its head.
Iterable<List<String>> _rows(File file) => file
    .readAsLinesSync()
    .where((line) => line.trim().isNotEmpty && !line.startsWith('#'))
    .map((line) => [for (final f in line.split('|')) f.trim()]);

/// What is wrong between the functions as they stand ([found], reads by name) and their lists ([sorted]): a sentence for
/// each new unsorted read, and one for each number that may fall now.
({List<String> unsorted, List<String> won}) compareClocks(Map<String, int> found, Map<String, int> sorted) => (
      unsorted: [
        for (final e in found.entries)
          if (e.value > (sorted[e.key] ?? 0)) '${e.key}: ${e.value}, sorted ${sorted[e.key] ?? 0}',
      ]..sort(),
      won: [
        for (final e in sorted.entries)
          if ((found[e.key] ?? 0) < e.value) '${e.key}: ${found[e.key] ?? 0} left of ${e.value}',
      ]..sort(),
    );
