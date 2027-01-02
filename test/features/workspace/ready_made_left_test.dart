// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a ready-made configuration still asks of the person, and what its page shows in the Demo.
import 'package:deskilo/core/demo/data/fake_workspace_templates.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/workspace/application/local_needs.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/local_setup.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:deskilo/features/workspace/presentation/creation_left_out.dart';
import 'package:deskilo/features/workspace/presentation/screens/template_detail_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/local_setup_views.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A setup whose first goal is an invoice, with [can] as the answer whether it can be written.
/// [steps] stand before that goal.
SetupStatus _status(SetupGoalAnswer can, {List<SetupStepStatus> steps = const []}) => SetupStatus(
  firstGoal: SetupFirstGoal(goal: SetupGoal.invoice, steps: steps, reached: false, can: can),
);

/// Says what is left in a business created from [templateId], and gives the page the person chose.
Future<List<String?>> _created(WidgetTester tester, String templateId, {KnownBusinessKind? kind, SetupGoalAnswer can = const SetupGoalUnchecked(), List<SetupStepStatus> steps = const []}) async {
  final chosen = <String?>[];
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () async => chosen.add(await sayWhatStayedOut(context, whatStayedOut(ref, 'ws-new', templateId, created: kind))),
          child: const Text('go'),
        ),
      ),
    ),
    overrides: [
      ...standardTestOverrides(workspace: _demo(), localSetup: FakeLocalSetupRepository(status: _status(can, steps: steps))),
    ],
  );
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
  return chosen;
}

/// The repository of the Demo with its ready-made configurations.
FakeWorkspaceRepository _demo() {
  return FakeWorkspaceRepository()..seedReadyMade();
}

void main() {
  testWidgets('a studio is told its prices and who teaches, in the timetable', (tester) async {
    await _created(tester, 'tpl-ready_studio', kind: KnownBusinessKind.studio);
    expect(find.textContaining('Who teaches: '), findsOneWidget);
    expect(find.textContaining('Your prices: '), findsNWidgets(2), reason: 'the services and the passes');
    expect(find.byKey(const ValueKey('configuration-left-open-${Routes.sessionTimetable}')), findsOneWidget);
  });

  testWidgets('a salon goes to its practitioners in one tap', (tester) async {
    final chosen = await _created(tester, 'tpl-ready_salon', kind: KnownBusinessKind.salon);
    expect(find.textContaining('Who takes the appointments: '), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('configuration-left-open-${Routes.sessionPractitioners}')));
    await tester.pumpAndSettle();
    expect(chosen, [Routes.sessionPractitioners]);
  });

  testWidgets('a shop is told of its first customer', (tester) async {
    await _created(tester, 'tpl-tiny', kind: KnownBusinessKind.shop, can: const SetupGoalLacks(SetupGoalPiece.noIdentity));
    expect(find.text('There is no customer yet.'), findsOneWidget);
    expect(find.byKey(const ValueKey('configuration-left-open-${Routes.moneyCustomers}')), findsOneWidget);
    expect(find.byType(TextButton), findsNWidgets(4), reason: 'the customer, the identity, OK, and the page below');
  });

  testWidgets('with nothing missing the business is ready', (tester) async {
    await _created(tester, 'tpl-tiny', can: const SetupGoalCan());
    expect(find.text('Everything is ready'), findsOneWidget);
    expect(find.text('You can write your first invoice.'), findsOneWidget);
  });

  testWidgets('a step the guide still counts as open: nobody is told that everything is ready', (tester) async {
    const open = SetupStepStatus(
      step: 'pricing',
      milestone: 'invoice',
      required: true,
      state: SetupStepState.needsConfiguration,
      route: '/setup/step/pricing',
    );
    await _created(tester, 'tpl-tiny', can: const SetupGoalCan(), steps: const [open]);
    expect(find.text('Everything is ready'), findsNothing);
  });

  test('prices without a currency are asked for in a sentence of their own, in five languages', () {
    const open = LocalSlot(kind: LocalSlotKind.prices, required: true, route: '/services', names: ['Yoga']);
    expect({
      for (final locale in AppLocalizations.supportedLocales) localSlotLabel(lookupAppLocalizations(locale), open),
    }, {'Your prices: Yoga', 'Ihre Preise: Yoga', 'Vos prix : Yoga', 'Sus precios: Yoga', 'I suoi prezzi: Yoga'});
  });

  testWidgets('in the Demo the page of the studio shows its classes; a search without a hit says so', (tester) async {
    await pumpApp(tester, TemplateDetailScreen(template: _demo().templates.firstWhere((t) => t.key == 'ready_studio')),
        overrides: standardTestOverrides(workspace: _demo()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('template-detail-none')), findsNothing);
    expect(find.text('Gentle yoga'), findsOneWidget, reason: 'the page begins with what it brings');
    await tester.scrollUntilVisible(find.byKey(const ValueKey('template-detail-all')), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('template-detail-all')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Gentle yoga');
    await tester.pumpAndSettle();
    expect(find.text('Gentle yoga'), findsWidgets);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No setting matches.'), findsOneWidget);
  });

  testWidgets('a configuration with nothing to show says that, not that no setting matches', (tester) async {
    const bare = WorkspaceTemplate(id: 'tpl-tiny', key: 'tiny', name: 'Tiny', visibility: TemplateVisibility.builtin);
    await pumpApp(tester, const TemplateDetailScreen(template: bare), overrides: standardTestOverrides(workspace: _demo()));
    await tester.pumpAndSettle();
    expect(find.text('This configuration has no settings to show.'), findsOneWidget);
  });
}
