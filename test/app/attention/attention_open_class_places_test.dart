// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The class places nobody paid for, on What needs you of whoever bills: how many and their sum, the same places the
// rosters show as open, those of past days included. The line opens the class that waits longest, where the desk settles
// it; it counts down as places are settled and is gone at the last one. A read that failed says so and is read again,
// and neither the number nor the sum of one business is shown for another.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/features/sessions/data/in_memory_open_places.dart';
import 'package:deskilo/features/sessions/data/in_memory_place_payments.dart';
import 'package:deskilo/features/sessions/data/in_memory_place_settlement.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/roster_payment.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/open_places_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

const _bills = {
  WorkspacePermission.manageBilling,
  WorkspacePermission.viewRoster,
};

/// Open places as a test answers them, by business; every question is counted.
class _Open implements OpenPlacesPort {
  _Open(this.answer);

  Future<List<OpenPlaces>> Function(String workspaceId) answer;
  int asked = 0;

  @override
  Future<List<OpenPlaces>> open(String workspaceId) {
    asked++;
    return answer(workspaceId);
  }
}

/// Barre of three days ago at 18.00, closed, where Walter owes his place; and today's Yin at 20.00, where Walter and Ines
/// owe theirs and Camille's pass paid hers.
Future<InMemorySessionRoster> _rosters() async {
  SessionRoster session(String id, DateTime start) => SessionRoster(
    sessionId: id,
    startsAt: start,
    endsAt: start.add(const Duration(hours: 1)),
    state: RosterSessionState.scheduled,
    service: id,
    practitioner: 'Ana',
    capacity: 12,
    places: const [],
  );
  final roster = InMemorySessionRoster(
    sessions: [
      session('yin', kTestNow.subtract(const Duration(minutes: 10))),
      session('barre', kTestNow.subtract(const Duration(days: 3))),
    ],
    mine: const {},
    now: () => kTestNow,
    payments: InMemoryPlacePayments(
      currency: 'EUR',
      prices: {'yin': 2000, 'barre': 1800},
      passes: {'camille': 10},
    ),
  );
  for (final (id, person) in [
    ('yin', 'walter'),
    ('yin', 'camille'),
    ('yin', 'ines'),
    ('barre', 'walter'),
  ]) {
    await roster.walkIn(
      'ws-1',
      requestId: '$id-$person',
      sessionId: id,
      client: ExistingClient(SessionClient(memberId: person, name: person)),
    );
  }
  roster.close('barre');
  return roster;
}

/// The app on [page], What needs you, for a person holding [held]; [alone] with no other kind of work, for a business of which
/// the fakes know nothing else.
Future<ProviderContainer> _pump(
  WidgetTester tester, {
  InMemorySessionRoster? roster,
  OpenPlacesPort? port,
  Set<WorkspacePermission> held = _bills,
  bool alone = false,
  String page = '/attention',
}) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final businesses = FakeWorkspaceRepository.withWorkspace();
  businesses.workspaces.add(
    const Workspace(
      id: 'ws-2',
      name: 'Studio Two',
      countryCode: 'DE',
      currencyCode: 'EUR',
      timezone: 'Europe/Berlin',
      inviteCode: 'TWO',
    ),
  );
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(workspace: businesses, sessionRoster: roster),
        if (port != null) openPlacesPortProvider.overrideWithValue(port),
        enabledFeaturesSyncProvider.overrideWithValue(
          alone
              ? const {
                  WorkspaceFeature.sessions,
                  WorkspaceFeature.decisionSurface,
                  WorkspaceFeature.workspaceOverview,
                }
              : {...WorkspaceFeature.values},
        ),
        myPermissionsProvider.overrideWithValue(held),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(DeskiloApp)),
  );
  container.read(routerProvider).go(page);
  await tester.pumpAndSettle();
  return container;
}

/// Settles every open place of the class [id] with an invoice, and has What needs you read again.
Future<void> _settle(
  WidgetTester tester,
  ProviderContainer container,
  InMemorySessionRoster roster,
  String id,
) async {
  final open = [...roster.sessionOf(id)!.openPlaces];
  for (final place in open) {
    await InMemoryPlaceSettlement(roster).settle(
      'ws-1',
      requestId: 'pay-${place.bookingId}',
      bookingId: place.bookingId,
      how: SettleHow.invoice,
    );
  }
  container.invalidate(openPlacesProvider);
  await tester.pumpAndSettle();
}

final _line = find.textContaining('classes, courses or appointments open');

void main() {
  testWidgets(
    'the open places are said once with their sum, open the oldest class, and are gone when all are settled',
    (tester) async {
      final roster = await _rosters();
      final container = await _pump(tester, roster: roster);
      expect(find.text('3 classes, courses or appointments open, €58.00'), findsOneWidget);
      await tester.tap(_line);
      await tester.pumpAndSettle();
      expect(
        find.text('barre'),
        findsWidgets,
        reason: 'the class of three days ago waits longest',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('roster-open-total')))
            .data,
        '1 open · €18.00',
      );
      container.read(routerProvider).pop();
      await tester.pumpAndSettle();
      await _settle(tester, container, roster, 'barre');
      expect(find.text('2 classes, courses or appointments open, €40.00'), findsOneWidget);
      await _settle(tester, container, roster, 'yin');
      expect(find.textContaining('class place'), findsNothing);
    },
  );

  test('the sum is what the rosters show as open, by currency', () async {
    final roster = await _rosters();
    final shown = [
      for (final id in ['yin', 'barre'])
        ...(await roster.roster(
          'ws-1',
          id,
        )).openPlaces.map((p) => p.payment!.openMinor!),
    ];
    final open = (await InMemoryOpenPlaces(roster).open('ws-1')).single;
    expect(
      (open.places, open.openMinor),
      (shown.length, shown.fold(0, (a, b) => a + b)),
    );
    expect((open.currency, open.oldestSessionId), ('EUR', 'barre'));
  });

  testWidgets('two currencies are two lines, never one sum', (tester) async {
    OpenPlaces of(String currency, int minor) => OpenPlaces(
      currency: currency,
      places: 2,
      openMinor: minor,
      oldestSessionId: 'yin',
      oldestStartsAt: kTestNow.subtract(const Duration(hours: 1)),
    );
    await _pump(
      tester,
      port: _Open((_) async => [of('EUR', 4000), of('GBP', 3000)]),
    );
    expect(find.text('2 classes, courses or appointments open, €40.00'), findsOneWidget);
    expect(find.text('2 classes, courses or appointments open, £30.00'), findsOneWidget);
  });

  testWidgets(
    'places that could not be read are said so, never as none, and a tap reads them again',
    (tester) async {
      final port = _Open((_) => Future.error(StateError('offline')));
      await _pump(tester, port: port);
      expect(_line, findsNothing);
      final unread = find.text('The class places still open could not be read');
      expect(unread, findsOneWidget);
      port.answer = (_) async => [
        OpenPlaces(
          currency: 'EUR',
          places: 1,
          openMinor: 2000,
          oldestSessionId: 'yin',
          oldestStartsAt: kTestNow,
        ),
      ];
      await tester.tap(unread);
      await tester.pumpAndSettle();
      expect(unread, findsNothing);
      expect(find.text('1 class, course or appointment open, €20.00'), findsOneWidget);
    },
  );

  testWidgets(
    'whoever does not manage the billing sees no line, and nothing is asked',
    (tester) async {
      final port = _Open((_) async => const []);
      await _pump(
        tester,
        port: port,
        held: const {
          WorkspacePermission.viewRoster,
          WorkspacePermission.manageServices,
        },
      );
      expect(port.asked, 0);
      expect(find.textContaining('class place'), findsNothing);
    },
  );

  test(
    'a row without its number or its amount is refused, never read as zero',
    () {
      const row = {
        'currency': 'EUR',
        'places': 3,
        'open_minor': 5800,
        'oldest_session_id': 's',
        'oldest_starts_at': '2026-12-01T09:00:00Z',
      };
      final open = OpenPlaces.fromRow(row);
      expect(
        (open.places, open.openMinor, open.oldestStartsAt),
        (3, 5800, DateTime.utc(2026, 12, 1, 9)),
      );
      for (final field in ['places', 'open_minor', 'currency']) {
        expect(
          () => OpenPlaces.fromRow({...row}..remove(field)),
          throwsA(anything),
          reason: field,
        );
      }
    },
  );

  for (final (name, page) in [
    ('What needs you', '/attention'),
    ('the Overview', '/workspace-overview'),
  ]) {
    testWidgets(
      'after a change of business no line of the business before is shown on $name',
      (tester) async {
        // Frames, not a settle: the page shows that it is loading.
        Future<void> frames() async {
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
        }

        final other = Completer<List<OpenPlaces>>();
        OpenPlaces of(int places, int minor) => OpenPlaces(
          currency: 'EUR',
          places: places,
          openMinor: minor,
          oldestSessionId: 'yin',
          oldestStartsAt: kTestNow,
        );
        final container = await _pump(
          tester,
          page: page,
          alone: true,
          port: _Open(
            (ws) => ws == 'ws-1' ? Future.value([of(3, 5800)]) : other.future,
          ),
        );
        expect(find.text('3 classes, courses or appointments open, €58.00'), findsOneWidget);
        container.read(activeWorkspaceIdProvider.notifier).activate('ws-2');
        await frames();
        expect(container.read(currentWorkspaceProvider).value?.id, 'ws-2');
        expect(_line, findsNothing);
        other.complete([of(2, 3000)]);
        await frames();
        expect(find.text('2 classes, courses or appointments open, €30.00'), findsOneWidget);
      },
    );
  }
}
