// SPDX-License-Identifier: AGPL-3.0-or-later
//
// In the Demo, a class saved with other usual places leaves its planned times alone, says how many, and brings them along
// at one press: the service editor, the sheet and the planner over the Demo's one timetable.
import 'package:deskilo/core/demo/data/demo_money.dart' show demoStudioClassId;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/money/presentation/widgets/service_sheet.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('other usual places of a class: the Demo says how many planned times keep the old ones, and they follow',
      (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);
    container.listen(authStateProvider, (_, _) {});
    await container.read(authStateProvider.future);
    final ws = (await container.read(currentWorkspaceProvider.future))!.id;
    await container.read(myMemberProvider.future);
    container.listen(enabledFeaturesSyncProvider, (_, _) {});
    await container.read(currentSettingsProvider.future);
    final yoga = fixture.money.services.singleWhere((s) => s.id == demoStudioClassId);
    final places = yoga.session.usualCapacity!;
    Future<int> planned(int capacity) async => (await container.read(sessionTimetableRepositoryProvider).entries(ws))
        .where((e) => e.serviceId == yoga.id && e.capacity == capacity)
        .length;
    final before = await planned(places);
    expect(before, greaterThan(0));

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () => ServiceEditor.open(context, ref, workspaceId: ws, service: yoga),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final field = find.descendant(
      of: find.byKey(const ValueKey('services-usual-capacity')),
      matching: find.byType(EditableText),
    );
    await tester.ensureVisible(field);
    await tester.enterText(field, '${places + 1}');
    await tester.ensureVisible(find.byKey(const ValueKey('services-save')));
    await tester.tap(find.byKey(const ValueKey('services-save')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('class-follow-count')), findsOneWidget);
    expect(await planned(places), before, reason: 'saving the class leaves the timetable alone');

    await tester.tap(find.byKey(const ValueKey('class-follow-act')));
    await tester.pumpAndSettle();
    expect(await planned(places + 1), greaterThan(0));
    expect(find.textContaining('the change.'), findsOneWidget);
  });
}
