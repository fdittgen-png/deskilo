// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4608 / #4644 -- the settings, stock, supplier and payment pages that take a desktop window (sections beside their
// cards, records as records, a form as a task) hold in every language and at the larger text: each page at a phone
// (390) and a desk (1440) in the five languages, with text at 1.3, has no overflow, no cut label and no unreachable
// action (`guardProblems`). The desk walk (desk_guard_pages_test) checks the same pages at 768 to 1920 in English.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'desk_walk_kit.dart';
import 'experience_guards.dart';

/// The pages of #4608 and #4644, and #4795's settings hub of section cards.
const _pages = [
  '/settings',
  '/nfc-config',
  '/availability',
  '/vat',
  '/business-privacy',
  '/stock/places',
  '/stock/reorder',
  '/stock/settings',
  '/money/suppliers',
  '/payment-methods',
  '/legal-identity',
  '/billing',
];

const _sizes = [Size(390, 844), Size(1440, 900)];

void main() {
  for (final path in _pages) {
    for (final language in const ['en', 'fr', 'de', 'es', 'it']) {
      for (final size in _sizes) {
        testWidgets('$path in $language at ${size.width.toInt()}, text at 1.3: nothing overflows', (tester) async {
          final semantics = tester.ensureSemantics();
          tester.platformDispatcher
            ..localesTestValue = [Locale(language)]
            ..textScaleFactorTestValue = 1.3;
          addTearDown(tester.platformDispatcher.clearLocalesTestValue);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await openWalkPage(tester, path, size);
          final problems = guardProblems(tester, width: size.width);
          semantics.dispose();
          expect(problems, isEmpty);
        });
      }
    }
  }
}
