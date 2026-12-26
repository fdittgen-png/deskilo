// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a test builds is let go once the test has ended. One process runs hundreds of tests, one after another, and an app that
// stays takes its memory from all that follow. flutter_test_config.dart, answerForTheDevice and the Demo's
// FakeAuthRepository see to it. This file notices when something holds an app again, for example after an upgrade of Riverpod.
import 'dart:developer' show reachabilityBarrier;

import 'package:deskilo/app/app.dart';
import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/demo_journey.dart';

final _number = Provider<int>((ref) => 1, name: 'number');

/// What the tests of this file built, by what it was, and held so that it can go.
final _built = <String, WeakReference<Object>>{};

/// Uses up memory until the process has thrown away what nobody holds, [times] times over.
Future<void> _tidy(int times) async {
  final goal = reachabilityBarrier + times;
  final filler = <List<int>>[];
  while (reachabilityBarrier < goal) {
    // the clean-up needs a pause to finish
    await Future<void>.delayed(Duration.zero);
    filler.add(List.generate(30000, (n) => n));
    if (filler.length > 100) filler.clear();
  }
}

void main() {
  test('a test reads a provider and ends', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(_number), 1);
    _built['the container'] = WeakReference(container);
  });

  // Twice, because the app that was started last may stay: a few places of the app remember the router of now.
  for (final time in ['first', 'last']) {
    testWidgets('a test starts the whole app and ends, the $time time', (tester) async {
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
  }

  test('afterwards nobody holds any of them', () async {
    await _tidy(3);
    expect([for (final MapEntry(:key, :value) in _built.entries) if (value.target != null) key], isEmpty,
        reason: 'the memory of every test before stays in use until its process ends; what holds an object says the '
            'getRetainingPath of the VM service');
  });
}
