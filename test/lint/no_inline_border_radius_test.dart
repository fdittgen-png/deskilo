// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Design-token lint: inline `BorderRadius.circular(n)` is banned in feature
// code — use the AppRadius tokens (spec §14, DESIGN_SYSTEM.md).

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

// #4746: AppRadius itself no longer calls BorderRadius.circular, so its
// exemption was stale and is gone: the rule holds in every file.

void main() {
  test('no inline BorderRadius.circular outside AppRadius', () {
    final violations = <String>[];

    final files = handWrittenDartFiles('lib');
    violations.addAll(
      scanLines(files, (line) => line.contains('BorderRadius.circular(')),
    );

    expect(
      violations,
      isEmpty,
      reason: 'Inline BorderRadius in: $violations — use AppRadius tokens.',
    );
  });
}
