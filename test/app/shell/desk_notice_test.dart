// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A notice at the desk ("The supplier is saved.") stays for a few seconds, and the next form may open beside the page
// in that time. The notice stands beside the menu, at the foot of the page, and never over the buttons of that form.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/ui/app_snack.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

/// The page's own scaffold, inside the desk's page area.
Finder get _page => find.descendant(of: _key('desk-page'), matching: find.byType(Scaffold)).first;

/// The notice's visible card: its outer box spans the room around it too.
Finder get _card => find.descendant(of: find.byType(SnackBar), matching: find.byType(Material)).first;

/// The app at the desk in a window of [size], the menu narrowed to its icons when [narrowed].
Future<void> _pump(WidgetTester tester, {required Size size, bool narrowed = false}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(deskRailCollapsed: InMemoryShellFlagStore(value: narrowed)),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go('/money/purchases');
  await tester.pumpAndSettle();
}

/// The time a form takes to come in: shorter than a notice stays.
Future<void> _second(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  for (final (width, narrowed) in [(840, false), (1024, false), (1200, false), (1280, false), (1280, true), (1920, false)]) {
    testWidgets('at $width${narrowed ? ' with the narrow menu' : ''}, a form opened under a notice keeps its buttons', (
      tester,
    ) async {
      await _pump(tester, size: Size(width.toDouble(), 900), narrowed: narrowed);
      final page = tester.element(_page);
      var saved = 0;
      AppSnack.success(page, 'The supplier is saved.');
      unawaited(
        showAppFormSheet(
          page,
          AppFormSheet(
            title: 'New order',
            submitLabel: 'Save the draft',
            submitKey: const ValueKey('save'),
            onSubmit: () async {
              saved++;
              return null;
            },
            builder: (context, refresh) => [const Text('Supplier')],
          ),
        ),
      );
      await _second(tester);

      final notice = tester.getRect(_card);
      for (final button in ['form-sheet-cancel', 'save']) {
        expect(notice.overlaps(tester.getRect(_key(button))), isFalse, reason: '$button under the notice at $notice');
      }
      expect(notice.left, greaterThanOrEqualTo(tester.getRect(_key('desk-navigation')).right));
      expect(notice.width, inInclusiveRange(320, 560));
      await tester.tap(_key('save'));
      await _second(tester);
      expect(saved, 1);
    });
  }
}
