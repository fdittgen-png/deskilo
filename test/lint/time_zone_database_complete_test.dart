// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The time-zone database is one per process, and loading one replaces the one
// loaded before. The app loads it in one place, which adds the old names to the
// package's short list: loaded elsewhere, the complete list would come back
// into the web app's first download. A test may load the complete list, never a
// smaller one: that leaves every later reader of the process unable to find
// UTC, and a shared test bundle turns it into a failure in an unrelated file.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// An import of any time-zone database of the timezone package.
final _anyDatabase = RegExp(r'package:timezone/data/');

/// An import of a time-zone database smaller than the complete one.
final _smallerDatabase = RegExp(r'package:timezone/data/latest(_10y)?\.dart');

/// The one file of the app that loads the database.
const _loader = 'lib/core/time/zone_database.dart';

void main() {
  test('the app loads the time-zone database in one place', () {
    final hits = scanLines(
      handWrittenDartFilesIn(const ['lib']),
      _anyDatabase.hasMatch,
    ).where((hit) => !hit.contains(_loader));
    expect(hits, isEmpty, reason: 'call loadTimeZones() of $_loader instead:\n${hits.join('\n')}');
  });

  test('a test loads the complete time-zone database, or the app\'s', () {
    final hits = scanLines(
      handWrittenDartFilesIn(const ['test', 'tool', 'packages']),
      _smallerDatabase.hasMatch,
    );
    expect(
      hits,
      isEmpty,
      reason:
          "import 'package:timezone/data/latest_all.dart' instead:\n"
          '${hits.join('\n')}',
    );
  });
}
