// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which services a person gives under which engagement, and the engagement each session is given under, on a phone (390)
// and at a desk (1440): an engagement added in the practitioner's sheet names the services it covers among those the
// sheet gives; under the practitioners, a session two engagements could be given under waits with both to choose from,
// and choosing one saves it and the session no longer waits; a choice made from an older read is refused in words and
// the list is read again; a session whose engagement has ended says so and offers none when none covers it.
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

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

const _sizes = {'phone': Size(390, 844), 'desk': Size(1440, 960)};

const _yoga = ServiceItem(
  id: 's-yoga',
  workspaceId: 'ws-1',
  name: 'Yoga',
  priceCents: 0,
  active: true,
  durationMinutes: 60,
  session: ServiceSessionFacts(offeredAs: ServiceOffer.klass, usualCapacity: 5),
);
const _lesson = ServiceItem(
  id: 's-lesson',
  workspaceId: 'ws-1',
  name: 'Private lesson',
  priceCents: 0,
  active: true,
  durationMinutes: 60,
  session: ServiceSessionFacts(offeredAs: ServiceOffer.appointment),
);

final _now = DateTime(2026, 12, 21, 8);

InMemoryPractitionerEngagements _engagements() =>
    InMemoryPractitionerEngagements(
      engagements: {
        'ws-1': [
          // Emil is the owner and a contractor for everything at once; Dalia's contract ended yesterday
          PractitionerEngagement(
            id: 'e-emil-owner',
            practitionerId: 'p-emil',
            kind: EngagementKind.owner,
            validFrom: DateTime(2026),
          ),
          PractitionerEngagement(
            id: 'e-emil-contract',
            practitionerId: 'p-emil',
            kind: EngagementKind.contractor,
            validFrom: DateTime(2026),
            supplierId: 'sup-emil',
          ),
          PractitionerEngagement(
            id: 'e-dalia-contract',
            practitionerId: 'p-dalia',
            kind: EngagementKind.contractor,
            validFrom: DateTime(2026),
            validUntil: DateTime(2026, 12, 20),
            supplierId: 'sup-dalia',
          ),
        ],
      },
    );

Future<(InMemorySessionEngagements, InMemoryPractitionerEngagements)> _pump(
  WidgetTester tester,
  Size size,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney()..services.addAll([_yoga, _lesson]);
  final engagements = _engagements();
  final sessions = InMemorySessionEngagements(
    engagements: engagements,
    now: () => _now,
    sessions: {
      'ws-1': [
        HeldSession(
          id: 'sess-emil',
          practitionerId: 'p-emil',
          practitionerName: 'Emil Brandt',
          serviceId: 's-yoga',
          serviceName: 'Yoga',
          startsAt: DateTime(2026, 12, 23, 10),
        ),
        HeldSession(
          id: 'sess-dalia',
          practitionerId: 'p-dalia',
          practitionerName: 'Dalia Okafor',
          serviceId: 's-lesson',
          serviceName: 'Private lesson',
          startsAt: DateTime(2026, 12, 24, 9),
          engagementId: 'e-dalia-contract',
        ),
      ],
    },
  );
  final resources = InMemorySessionResources(
    offered: (_, id) async => id == 's-yoga' || id == 's-lesson',
    practitioners: {
      'ws-1': const [
        SessionPractitioner(
          id: 'p-emil',
          displayName: 'Emil Brandt',
          serviceIds: {'s-yoga', 's-lesson'},
        ),
        SessionPractitioner(
          id: 'p-dalia',
          displayName: 'Dalia Okafor',
          serviceIds: {'s-lesson'},
        ),
      ],
    },
    engagements: engagements,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          money: money,
          sessionResources: resources,
          sessionEngagements: sessions,
        ),
        enabledFeaturesSyncProvider.overrideWithValue({
          ...WorkspaceFeature.values,
        }..remove(WorkspaceFeature.recordingPrivacy)),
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
  return (sessions, engagements);
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder.last);
  await tester.pumpAndSettle();
}

void main() {
  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    testWidgets(
      'a session two engagements could take waits, and the choice is saved ($name)',
      (tester) async {
        final (sessions, _) = await _pump(tester, size);
        expect(_key('session-engagement-waiting-sess-emil'), findsOneWidget);
        expect(
          find.text('Several engagements could be chosen'),
          findsOneWidget,
        );
        await _tap(tester, _key('session-engagement-choice-sess-emil'));
        expect(find.text('Owner'), findsWidgets);
        await _tap(tester, _key('session-engagement-choice-e-emil-contract'));
        expect(
          await sessions.engagementOf('ws-1', 'sess-emil'),
          'e-emil-contract',
        );
        expect(_key('session-engagement-waiting-sess-emil'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'a session whose engagement ended says so, with nothing to choose ($name)',
      (tester) async {
        await _pump(tester, size);
        expect(_key('session-engagement-waiting-sess-dalia'), findsOneWidget);
        expect(
          find.text(
            'Its engagement (Independent contractor) has ended by then',
          ),
          findsOneWidget,
        );
        expect(_key('session-engagement-choice-sess-dalia'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('an engagement added names the services it covers ($name)', (
      tester,
    ) async {
      final (_, engagements) = await _pump(tester, size);
      await _tap(tester, _key('session-practitioner-open-p-dalia'));
      await _tap(tester, _key('practitioner-engagement-add'));
      await _tap(tester, _key('practitioner-engagement-kind-owner'));
      // the sheet offers the services it gives Dalia, and no other
      expect(_key('practitioner-engagement-service-s-yoga'), findsNothing);
      await _tap(tester, _key('practitioner-engagement-service-s-lesson'));
      await _tap(tester, _key('practitioner-engagement-confirm'));
      expect(find.textContaining('Private lesson'), findsWidgets);
      await _tap(tester, _key('session-practitioner-save'));
      final owner = (await engagements.engagements(
        'ws-1',
        'p-dalia',
      )).firstWhere((e) => e.kind == EngagementKind.owner);
      expect(owner.serviceIds, {'s-lesson'});
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'a choice made from an older read is refused in words and the list is read again',
    (tester) async {
      final (sessions, _) = await _pump(tester, _sizes['desk']!);
      // another manager chooses first
      await sessions.choose(
        'ws-1',
        'sess-emil',
        'e-emil-owner',
        expectedRevision: 1,
      );
      await _tap(tester, _key('session-engagement-choice-sess-emil'));
      await _tap(tester, _key('session-engagement-choice-e-emil-contract'));
      expect(
        find.textContaining('Someone else changed this meanwhile'),
        findsOneWidget,
      );
      expect(await sessions.engagementOf('ws-1', 'sess-emil'), 'e-emil-owner');
      expect(_key('session-engagement-waiting-sess-emil'), findsNothing);
    },
  );
}
