// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line above every page of a visit, where the app mounts it: in `MaterialApp.builder`, above the Navigator, where no popup has a
// place to go.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/looking_around/data/look_scenario.dart';
import 'package:deskilo/core/looking_around/data/look_visit.dart';
import 'package:deskilo/core/looking_around/look_environment.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'look_samples.dart';

void main() {
  final looked = <(LookBusiness?, LookSight?)>[];
  var left = 0, again = 0;
  Future<void> Function()? begins;
  setUp(() {
    looked.clear();
    left = again = 0;
    begins = null;
  });

  Future<void> pump(WidgetTester tester, LookVisit? visit, {double width = 1000, double scale = 1, String language = 'en', Widget? page}) async {
    tester.view
      ..physicalSize = Size(width, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = MaterialApp(
      locale: Locale(language),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: page ?? FilledButton(onPressed: () {}, child: const Text('Create'))),
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        minScaleFactor: scale,
        child: LookControls(child: child!),
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [clockProvider.overrideWithValue(FixedClock(DateTime.utc(2027, 6, 30, 10)))],
        child: visit == null
            ? app
            : LookEnvironment(
                visit: visit,
                onLook: ({business, sight}) => looked.add((business, sight)),
                onAgain: () async {
                  again++;
                  await begins?.call();
                },
                onLeave: () => left++,
                child: app,
              ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('without a visit the app is as it is', (tester) async {
    await pump(tester, null);
    expect(find.byKey(const ValueKey('look-bar')), findsNothing);
    expect(Theme.of(tester.element(find.text('Create'))).filledButtonTheme.style, isNull);
  });

  testWidgets('the line says what this is, the day it stands on, the business and the eyes', (tester) async {
    await pump(tester, sampleVisit());
    expect(find.text('Example, look only · Jun 30, 2027'), findsOneWidget);
    expect(find.text('Mill, as owner'), findsOneWidget);
    await tester.tap(find.byKey(LookControls.leaveKey));
    expect(left, 1);
  });

  testWidgets('the eyes and the business change in the line itself', (tester) async {
    await pump(tester, sampleVisit());
    await tester.tap(find.byKey(LookControls.choiceKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(LookControls.sightKey(LookSight.member)));
    await tester.pumpAndSettle();
    expect(looked.single.$2, LookSight.member);
    expect(find.byKey(LookControls.sightKey(LookSight.owner)), findsNothing, reason: 'the choice folds again');
    await tester.tap(find.byKey(LookControls.choiceKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(LookControls.businessKey(sampleForge)));
    await tester.pumpAndSettle();
    expect(looked.last.$1?.name, 'Forge');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a visit that is over offers another one; a business that was taken away does not', (tester) async {
    await pump(tester, sampleVisit().endedBy(LookEnd.over));
    expect(find.text('The time of your visit is over.'), findsOneWidget);
    await tester.tap(find.byKey(LookControls.againKey));
    expect(again, 1);
    await pump(tester, sampleVisit().endedBy(LookEnd.closed));
    expect(find.text('This example is no longer shown.'), findsOneWidget);
    expect(find.byKey(LookControls.againKey), findsNothing);
    expect(find.byKey(LookControls.leaveKey), findsOneWidget);
  });

  testWidgets('a main action is quiet, and a form says beforehand that nothing is kept', (tester) async {
    Widget form() => AppFormSheet(title: 'New', submitLabel: 'Save', onSubmit: () async => null, builder: (_, _) => const []);
    await pump(tester, sampleVisit(), page: form());
    final theme = Theme.of(tester.element(find.text('Save')));
    expect(theme.filledButtonTheme.style?.backgroundColor?.resolve({}), theme.colorScheme.surfaceContainerHighest);
    expect(find.text('This is an example to look at: nothing entered here is saved.'), findsOneWidget);
    await pump(tester, null, page: form());
    expect(find.byKey(const ValueKey('look-nothing-kept')), findsNothing);
  });

  testWidgets('who hears the screen of a telephone leaves by a button with a name', (tester) async {
    await pump(tester, sampleVisit(), width: 390);
    expect(
      tester.getSemantics(find.byKey(LookControls.leaveKey)),
      isSemantics(label: 'Leave the example', isButton: true, hasTapAction: true),
    );
  });

  for (final language in ['en', 'de', 'fr', 'es', 'it']) {
    testWidgets('a telephone holds the line in $language, with large letters too', (tester) async {
      for (final (width, scale) in [(320.0, 2.0), (390.0, 1.0)]) {
        await pump(tester, sampleVisit(), width: width, scale: scale, language: language);
        await tester.tap(find.byKey(LookControls.choiceKey));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$width $scale');
        expect(tester.getSize(find.byKey(LookControls.leaveKey)).shortestSide, greaterThanOrEqualTo(48));
      }
    });
  }

  testWidgets('beginning again is asked once, and a refusal is said', (tester) async {
    final answer = Completer<void>();
    begins = () => answer.future;
    await pump(tester, sampleVisit().endedBy(LookEnd.over));
    await tester.tap(find.byKey(LookControls.againKey));
    await tester.pump();
    await tester.tap(find.byKey(LookControls.againKey), warnIfMissed: false);
    expect(again, 1);
    answer.completeError(const PostgrestException(message: 'no', code: DkCode.dkr38, details: '{"reason" : "visits_used"}'));
    await tester.pumpAndSettle();
    expect(find.text('No more visits today. Come back tomorrow.'), findsOneWidget);
    await tester.tap(find.byKey(LookControls.againKey));
    expect(again, 2, reason: 'and it can be tried once more');
  });
}
