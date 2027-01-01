// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Design-token lint: inline `BorderRadius.circular(n)` is banned in feature
// code — use the AppRadius tokens (spec §14, DESIGN_SYSTEM.md).

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

// #4746: AppRadius itself no longer calls BorderRadius.circular, so its
// exemption was stale and is gone: the rule holds in every file.

/// #5858 -- the board's own token: a package that knows no app has its radius in its BoardLook, which the host may set.
const _boardToken = 'BorderRadius.circular(BoardLook.of(context).radius)';

void main() {
  test('no inline BorderRadius.circular outside AppRadius', () {
    final violations = <String>[];

    final files = appAndPackageFiles();
    violations.addAll(
      scanLines(
        files,
        (line) => line.contains('BorderRadius.circular(') && !line.contains(_boardToken),
      ),
    );

    expect(
      violations,
      isEmpty,
      reason: 'Inline BorderRadius in: $violations — use AppRadius tokens.',
    );
  });
}
