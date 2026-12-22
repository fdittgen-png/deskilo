// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How long a test file is expected to run, so that the bundles of a shard end
// together (tool/test_bundles.dart).
//
// The length of its source says little: a walk of 4 kB can drive the app for
// two minutes, a table of 40 kB takes a second. seconds.txt names what one
// complete run measured; a file it does not name is estimated by its length.
import 'dart:convert';

import 'stream.dart';

/// A file is listed from this many seconds on. On 22 December 2026 that was one
/// file in six, with four fifths of all test time.
const listedFrom = 5;

/// The expected run time of test files, from the measured table.
class TestWeights {
  const TestWeights(this._seconds);

  /// Reads the table: each line holds the seconds and the path, `#` starts a
  /// comment line. A line for a file that no longer exists is harmless.
  factory TestWeights.parse(String text) {
    final seconds = <String, int>{};
    for (final line in const LineSplitter().convert(text)) {
      final m = RegExp(r'^(\d+) (\S+)$').firstMatch(line.trim());
      if (m != null) seconds[m.group(2)!] = int.parse(m.group(1)!);
    }
    return TestWeights(seconds);
  }

  final Map<String, int> _seconds;

  /// The milliseconds [path] is expected to take, its source being [length]
  /// characters long. An unlisted file was quicker than [listedFrom] seconds
  /// when the table was made, or is new: those took an eighth of a millisecond
  /// per character on average, so that is the estimate, below any listed file.
  int of(String path, int length) {
    final measured = _seconds[path];
    if (measured != null) return measured * 1000;
    return (length ~/ 8).clamp(1, (listedFrom - 1) * 1000);
  }
}

/// The names of [expected] by their expected milliseconds, the longest first;
/// equal ones in the order they came in.
List<String> longestFirst(Map<String, int> expected) {
  final order = expected.keys.toList();
  final place = {for (final (i, name) in order.indexed) name: i};
  return order..sort((a, b) {
    final byTime = expected[b]!.compareTo(expected[a]!);
    return byTime != 0 ? byTime : place[a]!.compareTo(place[b]!);
  });
}

/// The order in which [count] bundles start on [processes] processes, so that
/// neighbours do not run side by side. The bundles are cut from the files in the
/// order of their paths: neighbours hold tests of one kind, and three bundles of
/// demo journeys at once take more memory than a runner has. All bundles are
/// expected to take the same time, so they start in rounds of [processes], and a
/// round takes one from each part of the list: 9 on 3 start as 0 3 6, 1 4 7, 2 5 8.
List<int> neighboursApart(int count, int processes) {
  final rounds = (count / processes).ceil();
  return [
    for (var first = 0; first < rounds; first++)
      for (var i = first; i < count; i += rounds) i,
  ];
}

/// The seconds each file's own tests took in [streams], the per-file streams
/// scripts/test_shard_run.sh leaves. The load of a file is not counted: a
/// bundle is compiled once, whatever it holds.
Map<String, double> measuredSeconds(Iterable<String> streams) {
  final took = <String, double>{};
  for (final stream in streams) {
    final suites = <int, String>{};
    final running = <int, (String, int)>{};
    for (final line in const LineSplitter().convert(stream)) {
      if (line.trim().isEmpty) continue;
      final event = jsonDecode(line) as Map<String, dynamic>;
      switch (event['type']) {
        case 'suite':
          final suite = event['suite'] as Map<String, dynamic>;
          suites[suite['id'] as int] = relativeTestPath('${suite['path']}');
        case 'testStart':
          final test = event['test'] as Map<String, dynamic>;
          final file = suites[test['suiteID']];
          if (file == null || '${test['name']}'.startsWith('loading ')) break;
          running[test['id'] as int] = (file, event['time'] as int);
        case 'testDone':
          final started = running.remove(event['testID']);
          if (started == null) break;
          final (file, from) = started;
          final seconds = ((event['time'] as int) - from) / 1000;
          took[file] = (took[file] ?? 0) + seconds;
      }
    }
  }
  return took;
}

/// The table of [seconds] as seconds.txt holds it, by path, without the files
/// under [listedFrom].
String secondsTable(Map<String, double> seconds) {
  final listed = seconds.keys.where((f) => seconds[f]! >= listedFrom).toList();
  return [
    '# SPDX-License-Identifier: AGPL-3.0-or-later',
    '# The seconds a test file took in one complete run; quicker than $listedFrom s: not listed.',
    '# The bundles of a shard are cut by it (tool/test_bundles/weights.dart). Refresh it when',
    '# the shards of a merge run end more than two minutes apart:',
    "#   gh run download <a green merge run> -p 'testshard-*' -D <dir>",
    '#   dart run tool/test_bundles.dart seconds --out tool/test_bundles/seconds.txt \\',
    '#     --in <dir>/testshard-core-attempt-1/tests.jsonl --in <the next shard> ...',
    for (final f in listed..sort()) '${seconds[f]!.round()} $f',
    '',
  ].join('\n');
}
