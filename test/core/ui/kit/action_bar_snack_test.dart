// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4646 -- on a phone a settings page's Save stands in the action bar at its foot; the "Saved" notice that follows rose
// over that bar and hid its buttons for a few seconds. The notice now stands above the bar; with no bar on screen it
// keeps its usual place.
import 'package:deskilo/core/ui/app_snack.dart';
import 'package:deskilo/core/ui/kit/bottom_action_bar.dart'
    show BottomActionBarInset;
import 'package:deskilo/core/ui/kit/sectioned_page.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _page({required bool withActions}) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(
    body: Builder(
      builder: (context) => SectionedPage(
        id: 'snack',
        sections: [
          PageSection(
            id: 'one',
            title: 'One',
            children: [
              TextButton(
                key: const ValueKey('say-saved'),
                onPressed: () => AppSnack.success(context, 'Saved.'),
                child: const Text('Say saved'),
              ),
            ],
          ),
        ],
        actions: [
          if (withActions)
            FilledButton(
              key: const ValueKey('save'),
              onPressed: () {},
              child: const Text('Save'),
            ),
        ],
      ),
    ),
  ),
);

/// The notice's visible card (its outer box spans its margin too).
Finder get _card => find
    .descendant(of: find.byType(SnackBar), matching: find.byType(Material))
    .first;

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() => BottomActionBarInset.height.value = 0);

  testWidgets('on a phone the notice stands above the page\'s action bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_page(withActions: true));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('say-saved')));
    await _frames(tester);
    final snack = tester.getRect(_card);
    final save = tester.getRect(find.byKey(const ValueKey('save')));
    expect(
      snack.bottom,
      lessThanOrEqualTo(save.top),
      reason: 'the Save button stays visible under the notice',
    );
  });

  testWidgets('without an action bar the notice keeps its usual place', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_page(withActions: false));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('say-saved')));
    await _frames(tester);
    expect(tester.getRect(_card).bottom, greaterThan(844 - 40));
  });
}
