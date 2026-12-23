// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoicing home counts its customers only when everything the list is read from has answered: while a source is
// read for the first time or again, the list says that not everything is read, on a phone and at the desk, and a source
// that failed is named in the place of the list.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';

/// What the list says in the place of its count.
const _notAllRead = 'Not everything is read yet.';

/// The app on the invoicing home of a business that two customers owe, whose holds answer when [holds] says so.
Future<ProviderContainer> _pump(WidgetTester tester, Size size, Future<Map<String, String>> Function() holds) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney()..dunningRules = const DunningRules();
  for (final member in ['member-1', 'member-2']) {
    await money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: member, period: kTestPeriod);
  }
  // everything is on but the recording, which shows invented names
  final features = {...WorkspaceFeature.values}..remove(WorkspaceFeature.recordingPrivacy);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(
          money: money,
          clock: FixedClock(DateTime(2026, 6, 15, 12)),
          workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {for (final f in features) f.name: true}),
        ),
        testReadyWorkspaceContext(),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        dunningHoldsProvider.overrideWith((ref) => holds()),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final app = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  app.read(routerProvider).go('/invoices');
  await tester.pumpAndSettle();
  return app;
}

void main() {
  for (final (size, count, chip) in [
    (const Size(390, 844), '2 customers', null),
    (const Size(1440, 900), '2 shown', 'Open 2'),
  ]) {
    final width = '${size.width.toInt()} px';

    testWidgets('$width: the customers are counted once every source answered, not before', (tester) async {
      var holds = Completer<Map<String, String>>();
      final app = await _pump(tester, size, () => holds.future);
      expect(find.byKey(const ValueKey('invoicing-customer-member-1')), findsOneWidget);
      expect(find.text(_notAllRead), findsOneWidget);
      expect(find.textContaining(count), findsNothing);
      if (chip != null) expect(find.text(chip), findsNothing);

      holds.complete(const {});
      await tester.pumpAndSettle();
      expect(find.text(_notAllRead), findsNothing);
      expect(find.textContaining(count), findsOneWidget);
      if (chip != null) expect(find.text(chip), findsOneWidget);

      holds = Completer();
      app.invalidate(dunningHoldsProvider);
      await tester.pumpAndSettle();
      expect(find.text(_notAllRead), findsOneWidget, reason: 'read again: the list may still change');
      expect(find.textContaining(count), findsNothing);
      holds.complete(const {});
      await tester.pumpAndSettle();
      expect(find.textContaining(count), findsOneWidget);
    });

    testWidgets('$width: a source that failed is named, and nothing is counted', (tester) async {
      await _pump(tester, size, () async => throw StateError('the holds could not be read'));
      expect(find.byKey(const ValueKey('invoicing-failed-holds')), findsOneWidget);
      expect(find.textContaining(count), findsNothing);
      if (chip != null) expect(find.text(chip), findsNothing);
    });
  }
}
