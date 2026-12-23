// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4352 -- a practitioner's engagements in its sheet, on a phone (390) and at a desk (1440): each with its word and dates,
// an employee's line opening the member ("also an employee") and a contractor's the supplier ("also a supplier"); a
// practitioner without one reads "not stated"; a kind that names a supplier is offered greyed with its reason while the
// purchases are off; an engagement added and one ended are saved with the practitioner; an engagement added over another
// of its kind is refused in the dialog and nothing is added.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

const _sizes = {'phone': Size(390, 844), 'desk': Size(1440, 960)};

final _practitioners = {
  'ws-1': const [
    SessionPractitioner(id: 'p-dalia', displayName: 'Dalia Okafor'),
    SessionPractitioner(id: 'p-emil', displayName: 'Emil Brandt'),
    SessionPractitioner(id: 'p-tom', displayName: 'Tom Vidal'),
  ],
};

InMemoryPractitionerEngagements _engagements() =>
    InMemoryPractitionerEngagements(
      engagements: {
        'ws-1': [
          PractitionerEngagement(
            id: 'e-dalia',
            practitionerId: 'p-dalia',
            kind: EngagementKind.employee,
            validFrom: DateTime(2026),
            memberId: 'member-2',
          ),
          PractitionerEngagement(
            id: 'e-emil',
            practitionerId: 'p-emil',
            kind: EngagementKind.contractor,
            validFrom: DateTime(2026, 2),
            supplierId: 'sup-emil',
            supplierName: 'Emil Brandt Pilates',
          ),
        ],
      },
    );

Future<InMemoryPractitionerEngagements> _pump(
  WidgetTester tester,
  Size size, {
  bool purchases = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  final engagements = _engagements();
  final resources = InMemorySessionResources(
    offered: (_, _) async => false,
    practitioners: _practitioners,
    engagements: engagements,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, sessionResources: resources),
        enabledFeaturesSyncProvider.overrideWithValue({
          for (final f in WorkspaceFeature.values)
            if (f != WorkspaceFeature.recordingPrivacy && (purchases || f != WorkspaceFeature.purchases)) f,
        }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .push('/sessions/practitioners'),
  );
  await tester.pumpAndSettle();
  return engagements;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _open(WidgetTester tester, String id) =>
    _tap(tester, _key('session-practitioner-open-$id'));

void main() {
  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    testWidgets('the engagements read with their links ($name)', (
      tester,
    ) async {
      await _pump(tester, size);
      await _open(tester, 'p-dalia');
      expect(
        find.descendant(
          of: _key('practitioner-engagement-e-dalia'),
          matching: find.text('Employee'),
        ),
        findsOneWidget,
      );
      expect(_key('practitioner-engagement-member-e-dalia'), findsOneWidget);
      expect(find.text('Also an employee'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('"also a supplier" opens the supplier ($name)', (tester) async {
      await _pump(tester, size);
      await _open(tester, 'p-emil');
      expect(find.text('Independent contractor'), findsOneWidget);
      expect(
        find.text('Also a supplier · Emil Brandt Pilates'),
        findsOneWidget,
      );
      await _tap(tester, _key('practitioner-engagement-supplier-e-emil'));
      final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
      expect(
        router.routeInformationProvider.value.uri.path,
        '/money/suppliers/sup-emil',
      );
    });

    testWidgets(
      'a kind naming a supplier is greyed with its reason while the purchases are off ($name)',
      (tester) async {
        await _pump(tester, size, purchases: false);
        await _open(tester, 'p-tom');
        expect(_key('practitioner-engagements-not-stated'), findsOneWidget);
        await _tap(tester, _key('practitioner-engagement-add'));
        ChoiceChip chip(String kind) => tester.widget<ChoiceChip>(
          _key('practitioner-engagement-kind-$kind'),
        );
        expect(chip('contractor').onSelected, isNull);
        expect(chip('supplied').onSelected, isNull);
        expect(chip('employee').onSelected, isNotNull);
        expect(chip('owner').onSelected, isNotNull);
        expect(_key('practitioner-engagement-blocked-reason'), findsOneWidget);
        expect(
          find.text('Needs Purchases, which is off in this business'),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets('with the purchases on every kind can be chosen', (tester) async {
    await _pump(tester, _sizes['desk']!);
    await _open(tester, 'p-tom');
    await _tap(tester, _key('practitioner-engagement-add'));
    expect(
      tester
          .widget<ChoiceChip>(_key('practitioner-engagement-kind-contractor'))
          .onSelected,
      isNotNull,
    );
    expect(_key('practitioner-engagement-blocked-reason'), findsNothing);
  });

  testWidgets(
    'an engagement added and one ended are saved with the practitioner',
    (tester) async {
      final engagements = await _pump(tester, _sizes['phone']!);
      await _open(tester, 'p-dalia');
      await _tap(tester, _key('practitioner-engagement-end-e-dalia'));
      await _tap(tester, _key('practitioner-engagement-add'));
      await _tap(tester, _key('practitioner-engagement-kind-owner'));
      await _tap(tester, _key('practitioner-engagement-confirm'));
      expect(_key('practitioner-engagement-added-0'), findsOneWidget);
      await _tap(tester, _key('session-practitioner-save'));
      final kept = await engagements.engagements('ws-1', 'p-dalia');
      expect([
        for (final e in kept) e.kind,
      ], containsAll([EngagementKind.employee, EngagementKind.owner]));
      expect(kept.firstWhere((e) => e.id == 'e-dalia').validUntil, isNotNull);
    },
  );

  testWidgets(
    'an engagement over another of its kind is refused in the dialog',
    (tester) async {
      final engagements = await _pump(tester, _sizes['desk']!);
      await _open(tester, 'p-tom');
      await _tap(tester, _key('practitioner-engagement-add'));
      await _tap(tester, _key('practitioner-engagement-confirm'));
      await _tap(tester, _key('practitioner-engagement-add'));
      await _tap(tester, _key('practitioner-engagement-confirm'));
      expect(_key('practitioner-engagement-overlap'), findsOneWidget);
      expect(_key('practitioner-engagement-dialog'), findsOneWidget);
      await _tap(
        tester,
        find.descendant(
          of: _key('practitioner-engagement-dialog'),
          matching: find.text('Cancel'),
        ),
      );
      expect(_key('practitioner-engagement-added-1'), findsNothing);
      await _tap(tester, _key('session-practitioner-save'));
      expect(
        [
          for (final e in await engagements.engagements('ws-1', 'p-tom'))
            e.kind,
        ],
        [EngagementKind.owner],
      );
    },
  );
}
