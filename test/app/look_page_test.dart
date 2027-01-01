// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: the page in front of the made-up businesses offers each business with the ways in it has, and a visit that cannot begin
// says why at the business that was pressed.
import 'dart:async';

import 'package:deskilo/app/looking_around/look_page.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_loader.dart' show loadLookLibrary;
import 'package:deskilo/core/looking_around/data/look_door.dart';
import 'package:deskilo/core/looking_around/data/look_scenario.dart';
import 'package:deskilo/core/looking_around/look_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../core/looking_around/look_samples.dart';
import '../helpers/pump_app.dart';

class _Door implements LookDoor {
  _Door({this.scenarios = const [], this.begin, this.down = false});

  final List<LookScenario> scenarios;
  final Future<({String id, DateTime endsAt})> Function()? begin;
  bool down;

  @override
  Future<LookOffer> offer() async {
    if (down) throw const PostgrestException(message: 'down', code: '57014');
    return LookOffer(scenarios: scenarios, inSearchEngines: false);
  }

  @override
  Future<({String id, DateTime endsAt})> enter() => begin!();
}

void main() {
  Future<ProviderContainer> pump(WidgetTester tester, _Door door, {Locale locale = const Locale('en'), double width = 1000, double? textScale}) async {
    await pumpApp(
      tester,
      const LookPage(),
      overrides: [lookDoorProvider.overrideWithValue(door)],
      locale: locale,
      size: Size(width, 900),
      textScale: textScale,
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(LookPage)));
  }

  // the library of a visit is loaded when one begins; a test does not wait for the first time
  setUpAll(loadLookLibrary);

  final mill = sampleScenario().businesses.first;

  testWidgets('a scenario says its story and each business has its ways in', (tester) async {
    await pump(tester, _Door(scenarios: [sampleScenario()]));
    for (final business in sampleScenario().businesses) {
      expect(find.text(business.name), findsOneWidget);
      for (final sight in LookSight.values) {
        expect(find.byKey(LookPage.inKey(business.id, sight)), business.sights.containsKey(sight) ? findsOneWidget : findsNothing);
      }
    }
  });

  testWidgets('a way in begins one visit, however often it is pressed, and a screen reader can press it', (tester) async {
    final given = Completer<({String id, DateTime endsAt})>();
    var asked = 0;
    final container = await pump(tester, _Door(scenarios: [sampleScenario()], begin: () {
      asked++;
      return given.future;
    }));
    final semantics = tester.ensureSemantics();
    await tester.pump();
    expect(
      tester.getSemantics(find.bySemanticsLabel('Mill, Look as owner')),
      isSemantics(isButton: true, isEnabled: true, hasTapAction: true),
    );
    final way = find.byKey(LookPage.inKey(mill.id, LookSight.owner));
    await tester.tap(way);
    await tester.pump();
    await tester.tap(way, warnIfMissed: false);
    await tester.pump();
    given.complete((id: 'visit-1', endsAt: DateTime.utc(2100)));
    await tester.pumpAndSettle();
    expect(asked, 1);
    final visit = container.read(lookVisitProvider)!;
    expect((visit.id, visit.business.id, visit.sight), ('visit-1', mill.id, LookSight.owner));
    semantics.dispose();
  });

  testWidgets('a visit that is not given says why, and another way in may be tried', (tester) async {
    final container = await pump(tester, _Door(
      scenarios: [sampleScenario()],
      begin: () async => throw const PostgrestException(message: 'no', code: DkCode.dkr38, details: '{"reason":"visits_used"}'),
    ));
    await tester.tap(find.byKey(LookPage.inKey(mill.id, LookSight.owner)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('look-refused')), findsOneWidget);
    expect(container.read(lookVisitProvider), isNull);
    expect(tester.widget<FilledButton>(find.byKey(LookPage.inKey(mill.id, LookSight.owner))).enabled, isTrue);
  });

  testWidgets('a server that shows nothing says so; one that did not answer is asked again', (tester) async {
    final door = _Door(down: true);
    await pump(tester, door);
    await tester.pump(const Duration(minutes: 5)); // the read asks again by itself first, and gives up
    door.down = false;
    await tester.tap(find.byKey(LookPage.retryKey));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('look-nothing')), findsOneWidget);
  });

  for (final language in ['en', 'de', 'fr', 'es', 'it']) {
    testWidgets('a narrow telephone with large letters holds the page in $language', (tester) async {
      await pump(tester, _Door(scenarios: [sampleScenario()]), locale: Locale(language), width: 320, textScale: 2);
      expect(tester.takeException(), isNull);
    });
  }
}
