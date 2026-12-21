// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The time-zone database is one per process, and loading one replaces the
// one loaded before. The app loads the complete database (latest_all), link
// names such as UTC included. The smaller ones the timezone package also ships
// have no link names: one load of them, in the app or in a test, leaves every
// later reader of the process unable to find UTC, and a shared test bundle
// turns that into a failure in an unrelated file.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// An import of a time-zone database smaller than the complete one.
final _smallerDatabase = RegExp(r'package:timezone/data/latest(_10y)?\.dart');

void main() {
  test('only the complete time-zone database is ever loaded', () {
    final hits = scanLines(
      handWrittenDartFilesIn(const ['lib', 'test', 'tool', 'packages']),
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
