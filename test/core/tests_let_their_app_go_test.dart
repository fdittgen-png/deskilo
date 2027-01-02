// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a test builds is let go once the test has ended. One process runs hundreds of tests, one after another, and an app that
// stays takes its memory from all that follow. flutter_test_config.dart, answerForTheDevice and the Demo's
// FakeAuthRepository see to it. This file notices when something holds an app again, for example after an upgrade of Riverpod.
import 'dart:async' show unawaited;

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/presentation/demo_workspace.dart';
import 'package:flutter/material.dart' show EditableText, MaterialApp, Scaffold, ScaffoldMessenger, Size, SnackBar, TextField;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/demo_journey.dart';
import '../helpers/let_go.dart';
import '../helpers/screens/demo_journeys.dart' show pumpDemo;
import '../helpers/who_holds.dart';

final _number = Provider<int>((ref) => 1, name: 'number');

/// What the tests of this file built, by what it was, and held so that it can go.
final _built = <String, WeakReference<Object>>{};

void main() {
  // in a bundle its entrypoint stands on this stack, and it names the files that ran before this one
  final declared = StackTrace.current;

  test('a test reads a provider and ends', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(_number), 1);
    _built['the container'] = WeakReference(container);
  });

  // Most tests of a page say nothing of the device. Each field for text asks it a question all the same.
  testWidgets('a test that does not think of the device shows a field for text and ends', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      // what somebody types goes to the page, so the field holds the page
      child: MaterialApp(home: Scaffold(body: TextField(onChanged: (_) => container.read(_number)))),
    ));
    expect(find.byType(EditableText), findsOneWidget);
    _built['the page with a field'] = WeakReference(container);
  });

  // The Demo asks for a folder when it starts, and most tests that start it say nothing of the device.
  testWidgets('a test that does not think of the device asks for a folder and ends', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    const folders = MethodChannel('plugins.flutter.io/path_provider');
    unawaited(folders.invokeMethod<String>('getApplicationCacheDirectory').then((_) => container.read(_number)));
    _built['what waits for a folder'] = WeakReference(container);
  });

  /// The bare start of the app, the [time] time in this file; the parts of the first one are followed as well.
  void start(String time) => testWidgets('a test starts the whole app and ends, the $time time', (tester) async {
    // a wide window, whose first page has no bar at its end
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(DeskiloApp), findsOneWidget);
    _built['the $time app'] = WeakReference(journey.root);
    if (time == 'first') {
      _built['its router'] = WeakReference(GoRouter.of(tester.element(find.byType(Scaffold).first)));
      _built['the data of its Demo'] = WeakReference(journey.fixture);
    }
  });

  start('first');

  // A field for text asks the device for the actions it offers on a text.
  testWidgets('a test opens a page with a field to search in and ends', (tester) async {
    final journey = await pumpDemo(tester, openHub: false, size: const Size(1440, 1000));
    ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go('/money/purchase-orders');
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(find.byType(EditableText), findsWidgets);
    _built['the app with a field'] = WeakReference(journey.root);
    _built['the data of its Demo with a field'] = WeakReference(journey.fixture);
  });

  // The Demo starts anew with a notice on the screen, and the screen of the notice is gone before the notice has closed. No
  // page with a bar at its end comes after it: such a bar tidies the notices up as well.
  testWidgets('a test ends while a notice stands on the screen', (tester) async {
    final journey = await pumpDemo(tester);
    await tester.tap(find.byKey(DemoControls.resetKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(DemoControls.resetConfirmKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(SnackBar), findsOneWidget);
    _built['the app with a notice'] = WeakReference(journey.root);
    _built['the screen of the notice'] = WeakReference(ScaffoldMessenger.of(tester.element(find.byType(SnackBar))));
  });

  // The app that was started last may stay: a few places of the app remember the router of now.
  start('last');

  test('afterwards nobody holds any of them', () async {
    await throwAwayWhatNobodyHolds();
    final stillThere = [for (final MapEntry(:key, :value) in _built.entries) if (value.target != null) key];
    var who = '';
    if (stillThere.isNotEmpty) {
      final before = filesBefore('test/core/tests_let_their_app_go_test.dart', declared);
      who = '\n${await whoHolds(_built)}\nFiles that ran before in the same process: '
          '${before.isEmpty ? 'none' : '${before.length}, the last one first\n    ${before.reversed.join('\n    ')}'}';
    }
    expect(stillThere, isEmpty,
        reason: 'the memory of every test before stays in use until its process ends$who');
    // a failing run writes its whole memory down and reads it
  }, timeout: const Timeout(Duration(minutes: 5)));
}
