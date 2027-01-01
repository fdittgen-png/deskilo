// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The walk over the desks of records of the matrix: one page per desk and language, sized five times in two sizes of
// text. What the desk has to keep whole is read once, at the widest: it is the same in every size.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/records_desk.dart';
import '../ux/experience_guards.dart' show loadRealFonts;
import 'matrix.dart';

const _widths = [1280.0, 1200.0, 820.0, 360.0, 320.0];

/// Walks every desk of records in [language].
void walkRecordsDesks(String language) {
  setUpAll(loadRealFonts);

  for (final row in matrixRowsFor(MatrixAxis.records)) {
    testWidgets('${row.screen} in $language: every figure, date, document number and state is whole, its state has its '
        'heading and nothing scrolls sideways', (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await row.records!.pump(tester, Locale(language));
      final figures = row.records!.figures(tester);
      expect([for (final f in figures) ...f.values], isNotEmpty);
      final problems = <String>[];
      for (final text in [1.0, 2.0]) {
        tester.platformDispatcher.textScaleFactorTestValue = text;
        for (final width in _widths) {
          tester.view.physicalSize = Size(width, 1600);
          await tester.pumpAndSettle();
          final at = '${width.toInt()} px, text ${(text * 100).toInt()} %';
          problems.addAll([
            if (tester.takeException() case final Object e) '$at: $e',
            for (final p in deskProblems(tester, figures)) '$at: $p',
          ]);
        }
      }
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }
}
