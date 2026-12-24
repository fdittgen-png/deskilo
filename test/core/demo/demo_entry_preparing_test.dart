// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5218 -- from the visitor's choice until the Demo shows, the page says it
// is opening it and nothing behind it can be used: the screen it was started
// from never shows again in between, a second start does nothing, and a
// failed start keeps the example chosen for its retry. On a phone and at the
// desk.
import 'dart:async';

import 'package:deskilo/core/demo/demo_entry.dart';
import 'package:deskilo/core/demo/demo_examples.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_loader.dart';
import 'package:deskilo/core/demo/presentation/demo_entry_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A sign-in-like page with the Demo's offer; answers the container and how
/// often the offer was asked to start.
Future<ProviderContainer> _pump(WidgetTester tester, Future<void> Function() loader, double width) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      demoLibraryLoaderProvider.overrideWithValue(loader),
      demoPageProvider.overrideWithValue((online: () => true, reload: () => false)),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => Column(
              children: [
                const TextField(key: ValueKey('sign-in-email')),
                TextButton(
                  key: const ValueKey('offer'),
                  onPressed: () => offerDemoEntry(context, ref),
                  child: const Text('Explore'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  return container;
}

Future<void> _choose(WidgetTester tester, DemoExample example) async {
  await tester.tap(find.byKey(const ValueKey('offer')));
  await tester.pumpAndSettle();
  final row = find.byKey(ValueKey('demo-example-${example.name}'));
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUpAll(loadDemoLibrary);

  for (final width in [390.0, 1366.0]) {
    testWidgets('the page says the Demo is opening until it shows, and a second start does nothing '
        '(${width.toInt()} dp)', (tester) async {
      final fetched = Completer<void>();
      var fetches = 0;
      final container = await _pump(tester, () {
        fetches++;
        return fetched.future;
      }, width);
      await _choose(tester, DemoExample.values.first);

      expect(find.byKey(demoPreparingKey), findsOneWidget);
      expect(find.text('Opening the demo…'), findsOneWidget);
      expect(container.read(demoEntryProvider), isFalse);

      // the page behind is not used meanwhile: the barrier takes the taps
      await tester.tap(find.byKey(const ValueKey('offer')), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(BottomSheet), findsNothing, reason: 'no second explanation');
      expect(fetches, 1);

      fetched.complete();
      await tester.pumpAndSettle();
      expect(container.read(demoEntryProvider), isTrue);
      expect(container.read(pendingDemoLinkProvider), DemoExample.values.first.link);
      expect(find.byKey(demoPreparingKey), findsNothing);
    });
  }

  testWidgets('a failed start says so, and trying again opens the example chosen, without asking again', (
    tester,
  ) async {
    var fetches = 0;
    final container = await _pump(tester, () async {
      fetches++;
      if (fetches == 1) throw StateError('offline');
    }, 390);
    final example = DemoExample.values.last;
    await _choose(tester, example);
    await tester.pumpAndSettle();

    expect(find.byKey(demoPreparingKey), findsNothing, reason: 'the status leaves with the failure');
    expect(find.textContaining('The demo could not be opened. Your workspace is unchanged.'), findsOneWidget);
    // it waits: trying again is what is left to do
    await tester.pump(const Duration(minutes: 1));
    expect(container.read(demoEntryProvider), isFalse);

    await tester.tap(find.byKey(const ValueKey('snack-way-out')));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing, reason: 'the choice was made; it is not asked again');
    expect(fetches, 2);
    expect(container.read(demoEntryProvider), isTrue);
    expect(container.read(pendingDemoLinkProvider), example.link);
  });
}
