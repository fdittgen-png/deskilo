// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The owner of the Demo's test business sets another date, reads it on the strip of every page, lets the days before it run and
// goes back to real time. The page is found by the search with everyday words, and the real business beside it keeps real time.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/seed/demo_twin_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/search/presentation/search_palette.dart' show searchDebounce;
import 'package:deskilo/features/workspace/providers/workspace_clock_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/already_here_port.dart' show pressKey;
import '../../helpers/demo_journey.dart';

/// Opens the Demo as the owner of the first business; answers the container its pages read.
Future<ProviderContainer> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  journey.root.read(pendingDemoLinkProvider.notifier).hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/reserve'}));
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
}

/// Goes to [location] and waits for its page.
Future<void> _go(WidgetTester tester, String location) async {
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go(location);
  await tester.pumpAndSettle();
}

/// Opens the search and types [text].
Future<void> _find(WidgetTester tester, String text) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('search-field')), text);
  await tester.pump(searchDebounce);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the owner sets a date, sees it on the strip, runs the days and goes back to real time', (tester) async {
    final demo = await _open(tester);
    final real = demo.read(realClockProvider).now();
    final banner = find.byKey(const ValueKey('chosen-date-banner'));

    // the real business has no such page
    await _go(tester, Routes.workspaceSettings);
    expect(find.byKey(const ValueKey('system-date-row')), findsNothing);

    await demo.read(activeWorkspaceIdProvider.notifier).select(demoTwinSpaceId);
    await tester.pumpAndSettle();
    expect(banner, findsNothing, reason: 'a test business has real time until somebody chooses');
    expect(demo.read(clockProvider).now(), real);

    // everyday words find the page, and so does the row in the settings
    await _find(tester, 'month end');
    await pressKey(tester, 'search-result-page:system-date');
    expect(find.byKey(const ValueKey('system-date-day')), findsOneWidget);
    await _go(tester, Routes.workspaceSettings);
    await pressKey(tester, 'system-date-row');
    await pressKey(tester, 'system-date-next-day');
    await pressKey(tester, 'system-date-next-day');
    await pressKey(tester, 'system-date-apply');
    await tester.pumpAndSettle();
    final clock = (await demo.read(workspaceClockProvider(demoTwinSpaceId).future))!.clock;
    expect((clock.dated, clock.daysLeft), (true, 0), reason: 'both days have run');
    expect(find.byKey(const ValueKey('system-date-now')), findsOneWidget);

    await _go(tester, Routes.reserve);
    expect(banner, findsOneWidget);
    expect(demo.read(clockProvider).now().difference(real).inDays, 2);
    expect(demo.read(realClockProvider).now(), real);

    // the real business beside it has nothing of this
    await demo.read(activeWorkspaceIdProvider.notifier).select('ws-1');
    await tester.pumpAndSettle();
    expect(banner, findsNothing);
    expect(demo.read(clockProvider).now(), real);

    await demo.read(activeWorkspaceIdProvider.notifier).select(demoTwinSpaceId);
    await tester.pumpAndSettle();
    await pressKey(tester, 'chosen-date-banner-action');
    await pressKey(tester, 'system-date-reset');
    await tester.pumpAndSettle();
    await _go(tester, Routes.reserve);
    expect(banner, findsNothing);
    expect(demo.read(clockProvider).now(), real);
  });
}
