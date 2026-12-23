// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The class form asks whoever gives the class themselves, once, whether clients may read their name: the agreement is
// kept on their practitioner record and the question is gone; nobody is asked for somebody else, and nobody who agreed.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

/// The member the tests' business is read as.
const _me = 'member-1';

final _ask = _key('session-teacher-show-name');

/// Scrolls to [finder] and taps it.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// The form of a new yoga class with Ana, who [agreed] or not, chosen; she is the reader when [mine].
Future<InMemorySessionResources> _formWithAna(WidgetTester tester, {required bool mine, bool agreed = false}) async {
  tester.view.physicalSize = const Size(1440, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  final yoga = await money.commercialTerms.createService('ws-1',
      name: 'Yoga', priceCents: 1500, details: const ServiceDetails(durationMinutes: 60));
  await money.commercialTerms.updateService(yoga.id,
      const ServiceChange(session: ServiceSessionFacts(offeredAs: ServiceOffer.klass, usualCapacity: 12)));
  final resources = InMemorySessionResources(
    offered: (_, _) async => true,
    rooms: {
      'ws-1': const [SessionRoom(id: 'room-1', name: 'Studio 1', capacity: 14)],
    },
    practitioners: {
      'ws-1': [
        SessionPractitioner(
          id: 'ana',
          displayName: 'Ana',
          memberId: mine ? _me : 'somebody-else',
          publicConsent: agreed,
          serviceIds: {yoga.id},
        ),
      ],
    },
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          money: money,
          sessionResources: resources,
          sessionTimetable: InMemorySessionTimetable(today: () => DateTime(2026, 3, 2), location: () => tz.UTC),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  expect(container.read(myMemberProvider).value?.id, _me, reason: 'the reader of the tests');
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/sessions/timetable'));
  await tester.pumpAndSettle();
  await tester.tap(_key('session-timetable-add'));
  await tester.pumpAndSettle();
  expect(_ask, findsNothing, reason: 'nobody is chosen yet');
  await _tap(tester, _key('session-timetable-service-${yoga.id}'));
  await _tap(tester, _key('session-timetable-practitioner-ana'));
  return resources;
}

void main() {
  testWidgets('who gives the class agrees to be named once, and is not asked again', (tester) async {
    final resources = await _formWithAna(tester, mine: true);
    expect(find.descendant(of: _ask, matching: find.text('Show my name to clients')), findsOneWidget);

    await _tap(tester, find.descendant(of: _ask, matching: find.byType(Switch)));

    expect((await resources.practitioners('ws-1')).single.publicConsent, isTrue);
    expect(_ask, findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('nobody is asked for somebody else', (tester) async {
    await _formWithAna(tester, mine: false);
    expect(_ask, findsNothing);
  });

  testWidgets('who agreed already is not asked', (tester) async {
    await _formWithAna(tester, mine: true, agreed: true);
    expect(_ask, findsNothing);
  });
}
