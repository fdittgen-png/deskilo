// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sample invoice of the setup guide speaks of the business it is shown
// to: a member and a membership only where fees are charged, else a customer.
import 'package:deskilo/features/money/presentation/widgets/setup_sample_invoice.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Shows the sample invoice of a business with the functions [features].
Future<void> _pump(WidgetTester tester, Set<WorkspaceFeature> features, {Locale locale = const Locale('en')}) async {
  await pumpApp(
    tester,
    Consumer(
      builder: (context, ref, _) {
        final report = setupSampleReport(context, ref);
        return Scaffold(
          body: report == null ? null : SingleChildScrollView(child: SetupSampleSheet(report: report)),
        );
      },
    ),
    size: const Size(1000, 1400),
    locale: locale,
    overrides: [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
      enabledFeaturesSyncProvider.overrideWithValue(features),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('without membership fees it bills a customer an example line', (tester) async {
    await _pump(tester, const {WorkspaceFeature.invoicing});
    expect(find.textContaining('A customer'), findsWidgets);
    expect(find.textContaining('Example line'), findsOneWidget);
    expect(find.textContaining('A member'), findsNothing);
    expect(find.textContaining('Membership'), findsNothing);
  });

  testWidgets('with membership fees it bills a member the membership', (tester) async {
    await _pump(tester, const {WorkspaceFeature.invoicing, WorkspaceFeature.subscriptionInvoices});
    expect(find.textContaining('A member'), findsWidgets);
    expect(find.textContaining('Membership'), findsOneWidget);
    expect(find.textContaining('A customer'), findsNothing);
    expect(find.textContaining('Example line'), findsNothing);
  });
}
