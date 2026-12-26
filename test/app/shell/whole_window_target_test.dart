// SPDX-License-Identifier: AGPL-3.0-or-later
//
// With a screen reader on, a tap on an empty place of a page does nothing. A control that is no node of its own hands its
// tap to what surrounds it, in the end to the whole window: then every empty place is that control. Looked at on pages of a
// business at the desk, where the sidebar's head stands beside them, and in the menu of a phone.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_journey.dart';
import '../../helpers/mock_providers.dart';
import '../../ux/experience_guards.dart' show tappableRects;

/// The widget with the value key [key].
Finder _key(String key) => find.byKey(ValueKey(key));

/// Lets the page load and its movements end.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Gives the test a window of [size].
void _window(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The names of the controls that cover most of [window].
List<String> _everywhere(WidgetTester tester, Size window) => [
  for (final t in tappableRects(tester))
    if (t.rect.width * t.rect.height > window.width * window.height * 0.7) t.label,
];

/// The one node a screen reader stops on for [control], as it reads it.
SemanticsData _read(WidgetTester tester, Finder control) => tester.getSemantics(control).getSemanticsData();

void main() {
  for (final width in const [1280.0, 1440.0]) {
    testWidgets('at ${width.toInt()} no control of a business covers the window, on any page', (tester) async {
      final window = Size(width, 1000);
      _window(tester, window);
      final semantics = tester.ensureSemantics();
      final journey = DemoJourney.start();
      addTearDown(journey.dispose);
      journey.root
          .read(pendingDemoLinkProvider.notifier)
          .hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/workspace-overview'}));
      await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
      await _frames(tester);
      final router = GoRouter.of(tester.element(_key('shell-sidebar')));

      for (final page in const ['/workspace-overview', '/calendar', '/money/orders', '/money/orders/new/edit', '/stock', '/settings']) {
        router.go(page);
        await _frames(tester);
        expect(_everywhere(tester, window), isEmpty, reason: page);
      }

      router.go('/workspace-overview');
      await _frames(tester);
      // Two stops, each with its own name and its own tap.
      final houses = _key('drawer-houses');
      final back = _key('drawer-back-to-me');
      expect(tester.getSemantics(houses).id, isNot(tester.getSemantics(back).id));
      expect(_read(tester, houses).label, 'Atelier du Marché');
      expect(_read(tester, houses).tooltip, 'The other houses of the organisation');
      expect(_read(tester, back).label, contains('Back to Me'));
      expect(_read(tester, back).tooltip, isEmpty);
      for (final control in [houses, back]) {
        expect(_read(tester, control).hasAction(SemanticsAction.tap), isTrue);
        expect(tester.getSemantics(control).rect.height, lessThan(120));
      }
      // The person's own pages have a sidebar of their own.
      router.go('/me');
      await _frames(tester);
      expect(_everywhere(tester, window), isEmpty, reason: '/me');
      semantics.dispose();
    });
  }

  testWidgets('on a phone no line of the menu covers the menu or the window', (tester) async {
    const window = Size(390, 844);
    _window(tester, window);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
          webShellProvider.overrideWithValue(true),
        ],
        child: const DeskiloApp(),
      ),
    );
    await _frames(tester);
    expect(_everywhere(tester, window), isEmpty);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await _frames(tester);

    final menu = tester.getRect(_key('shell-drawer'));
    final lines = [for (final t in tappableRects(tester)) if (t.label.contains('Back to Me')) t.rect];
    expect(lines, hasLength(1));
    expect(lines.single.height, lessThan(menu.height / 4));
    semantics.dispose();
  });
}
