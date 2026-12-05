// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4621 -- the summary of a person's businesses: one card per business with today and what is owed in its own
// currency; a business that did not answer, or whose figures the person may not read, keeps its card and says so,
// and the others are shown all the same; amounts are totalled only within one currency; the decisions of a business
// that failed to read are said apart; it fits a phone and a desk.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/desk_businesses/business_decisions.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/workspace/domain/businesses_summary.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/businesses_summary_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

class _Rows implements BusinessesSummaryPort {
  @override
  Future<List<BusinessSummary>> read() async => const [
    BusinessSummary(workspaceId: 'ws-a', name: 'Atelier Lyon', currency: 'EUR', bookingsToday: 5, sessionsToday: 2,
        unpaidCount: 3, overdueCount: 1, overdueMinor: 12000),
    BusinessSummary(workspaceId: 'ws-m', name: 'Navigli Milano', currency: 'EUR', bookingsToday: 1,
        unpaidCount: 2, overdueCount: 2, overdueMinor: 30000),
    BusinessSummary(workspaceId: 'ws-z', name: 'Zurich House', currency: 'CHF', bookingsToday: 0,
        withheld: SummaryWithheld.notPermitted),
    BusinessSummary(workspaceId: 'ws-x', name: 'Xanadu Studio', currency: 'EUR', failed: true),
  ];
}

Future<void> _pump(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        businessesSummaryPortProvider.overrideWithValue(_Rows()),
        businessDecisionsProvider('ws-a').overrideWith((ref) async => 2),
        businessDecisionsProvider('ws-m').overrideWith((ref) async => 0),
        businessDecisionsProvider('ws-z').overrideWith((ref) async => throw StateError('not answered')),
        businessDecisionsProvider('ws-x').overrideWith((ref) async => 0),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.businesses));
  await tester.pumpAndSettle();
}

Finder _in(String ws, Finder f) => find.descendant(of: find.byKey(ValueKey('business-$ws')), matching: f);

void main() {
  for (final size in const [Size(1280, 1000), Size(390, 844)]) {
    testWidgets('at ${size.width.toInt()}: every business has its card, each says what it can', (tester) async {
      await _pump(tester, size);
      expect(find.text('My businesses'), findsWidgets);
      for (final ws in ['ws-a', 'ws-m', 'ws-z', 'ws-x']) {
        await tester.scrollUntilVisible(find.byKey(ValueKey('business-$ws')), 200, scrollable: find.byType(Scrollable).first);
        expect(find.byKey(ValueKey('business-$ws')), findsOneWidget);
      }
      expect(_in('ws-a', find.text('Today: 5 bookings, 2 sessions')), findsOneWidget);
      expect(_in('ws-a', find.text('2 decisions wait for you')), findsOneWidget);
      expect(_in('ws-m', find.text('No decision waits for you')), findsOneWidget);
      expect(_in('ws-z', find.text('Its figures are not yours to read.')), findsOneWidget);
      expect(_in('ws-z', find.textContaining('could not be read')), findsOneWidget, reason: 'its decisions failed alone');
      expect(_in('ws-x', find.text('This business did not answer.')), findsOneWidget);
      expect(_in('ws-x', find.byKey(const ValueKey('business-retry-ws-x'))), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the EUR businesses are totalled together, the CHF one never with them', (tester) async {
    await _pump(tester, const Size(1280, 1000));
    expect(find.byKey(const ValueKey('businesses-total-EUR')), findsOneWidget);
    expect(find.byKey(const ValueKey('businesses-total-CHF')), findsNothing);
    final total = tester.widget<Text>(find.byKey(const ValueKey('businesses-total-EUR'))).data!;
    expect(total, contains('3 businesses'));
    expect(total, contains('without the ones that gave no figure'), reason: 'Xanadu did not answer');
  });
}
