// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question about a short way, on a phone: it names the change and the time, never the other place.
import 'package:deskilo/app/desk_planner/desk_planner_travel.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a written reason is answered without its blanks, going back answers nothing', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final answers = <String?>[];
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => answers.add(await askTravelReason(context, change: 'Yoga · Wed 09:15')),
          child: const Text('ask'),
        ),
      ),
    ));
    Future<void> ask() async {
      await tester.tap(find.text('ask'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await ask();
    expect(find.text('Yoga · Wed 09:15'), findsOneWidget);
    expect(find.textContaining('shorter than the minutes set for this person'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('planner-travel-reason')), '  By bicycle ');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('planner-travel-go-on')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await ask();
    await tester.tap(find.byKey(const ValueKey('planner-travel-back')));
    await tester.pump();
    expect(answers, ['By bicycle', null]);
    expect(tester.takeException(), isNull);
  });
}
