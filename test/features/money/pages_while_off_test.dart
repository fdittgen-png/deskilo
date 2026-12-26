// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the server refuses while a function of tax, money, services or customers is switched off is not offered: the
// steps of the setup guide say that their function is off, the reminder rules cannot be opened, and a field that picks
// a customer offers no new one.
import 'package:deskilo/app/routes/setup_grow_pages.dart';
import 'package:deskilo/app/routes/setup_run_pages.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/presentation/invoicing/reminder_mode_line.dart';
import 'package:deskilo/features/money/presentation/widgets/new_billing_customer.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_step_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/switched_off_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/workspace_settings_screen.dart' show pumpWorkspaceSettings;
import '../../helpers/section_jump.dart';

/// Every step whose answers the server refuses while its function is off.
const _steps = {
  'services': WorkspaceFeature.services,
  'online_payments': WorkspaceFeature.onlinePayments,
  'vat': WorkspaceFeature.vatManagement,
  'numbering': WorkspaceFeature.numberSequences,
  'documents': WorkspaceFeature.invoicePdfTemplate,
  'reminders': WorkspaceFeature.dunning,
};

/// A business with every function on besides [off].
FakeWorkspaceRepository _business([WorkspaceFeature? off]) => FakeWorkspaceRepository.withWorkspace(
      featureFlags: {for (final f in WorkspaceFeature.values) f.dbKey: f != off},
    );

/// Draws [page] in a business where [off] is switched off.
Future<void> _pump(WidgetTester tester, Widget page, {WorkspaceFeature? off}) async {
  await pumpApp(
    tester,
    page,
    size: const Size(390, 2400),
    overrides: [
      ...standardTestOverrides(workspace: _business(off)),
      dunningRulesProvider.overrideWith((ref) async => const DunningRules()),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  final closed = find.byKey(const ValueKey('setup-step-switched-off'));

  for (final MapEntry(key: step, value: feature) in _steps.entries) {
    testWidgets('the step $step of the setup guide says that ${feature.name} is off, and offers nothing', (tester) async {
      final page = SetupStepScreen(stepId: step, runPages: setupRunPages, growPages: setupGrowPages);
      await _pump(tester, page, off: feature);
      expect(closed, findsOneWidget);
      expect(tester.widget<SwitchedOffNotice>(find.byType(SwitchedOffNotice)).feature, feature);
      expect(find.byKey(const ValueKey('switched-off-switch-on')), findsOneWidget, reason: 'the owner may switch it on');
      expect(find.byKey(const ValueKey('setup-step-one-column')), findsNothing);
    });

    testWidgets('the step $step is the step itself while ${feature.name} is on', (tester) async {
      await _pump(tester, SetupStepScreen(stepId: step, runPages: setupRunPages, growPages: setupGrowPages));
      expect(closed, findsNothing);
      expect(find.byKey(const ValueKey('setup-step-one-column')), findsOneWidget);
    });
  }

  testWidgets('the line of the reminders leads to their rules only while reminders are on', (tester) async {
    await _pump(tester, const Scaffold(body: ReminderModeLine()));
    expect(find.byKey(const ValueKey('reminder-mode-rules')), findsOneWidget);
    await _pump(tester, const Scaffold(body: ReminderModeLine()), off: WorkspaceFeature.dunning);
    expect(find.byKey(const ValueKey('reminder-mode-rules')), findsNothing);
    expect(find.byKey(const ValueKey('reminder-mode-text')), findsOneWidget);
  });

  testWidgets('a field that picks a customer offers a new one only while customers are on', (tester) async {
    final page = Scaffold(
      body: WithNewBillingCustomer(
        workspaceId: 'ws-1',
        onMade: (_) {},
        builder: (add) => Text(add == null ? 'no new one' : 'a new one'),
      ),
    );
    await _pump(tester, page);
    expect(find.text('a new one'), findsOneWidget);
    await _pump(tester, page, off: WorkspaceFeature.billingCustomers);
    expect(find.text('no new one'), findsOneWidget);
  });

  for (final off in [null, WorkspaceFeature.dunning]) {
    testWidgets('the settings ${off == null ? 'offer' : 'do not offer'} the reminder rules', (tester) async {
      await pumpWorkspaceSettings(tester, repository: _business(off), expand: false);
      await tapSection(tester, 'workspace-section-payments');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('workspaceSettingsReports')), findsOneWidget);
      expect(find.byKey(const Key('workspaceSettingsDunning')), off == null ? findsOneWidget : findsNothing);
    });
  }
}
