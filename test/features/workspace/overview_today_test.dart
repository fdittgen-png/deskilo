// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- the Overview's Today: for a business with places and a reader of
// everyone's reservations, the rest of the day's bookings with their person,
// time and status in words; nothing for a reader without the right or a
// business without places; a failed read says so with Try again, never an
// empty day.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

final _now = DateTime.utc(2026, 5, 13, 10);

Reservation _booking(String id, {required int from, required int to, ReservationStatus status = ReservationStatus.reserved}) =>
    Reservation(
      id: id,
      workspaceId: 'ws-1',
      memberId: 'member-2',
      startsAt: DateTime.utc(2026, 5, 13, from),
      endsAt: DateTime.utc(2026, 5, 13, to),
      status: status,
    );

Future<void> _overview(
  WidgetTester tester, {
  Set<WorkspacePermission>? rights,
  Set<WorkspaceFeature>? features,
  Future<List<Reservation>> Function()? bookings,
}) async {
  tester.view.physicalSize = const Size(1440, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), clock: FixedClock(_now)),
        enabledFeaturesSyncProvider.overrideWithValue(features ?? WorkspaceFeature.values.toSet()),
        myPermissionsProvider.overrideWithValue(rights ?? WorkspacePermission.values.toSet()),
        attentionProvider.overrideWith((ref) async => const []),
        levelsProvider.overrideWith((ref) async => const <Level>[]),
        memberNamesProvider.overrideWith((ref) async => {'member-2': 'Ana'}),
        reservationsForDayProvider.overrideWith(
          (ref, day) =>
              bookings?.call() ??
              Future.value([
                _booking('done', from: 7, to: 9, status: ReservationStatus.completed),
                _booking('next', from: 11, to: 12),
              ]),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  container.read(routerProvider).go('/workspace-overview');
  await tester.pumpAndSettle();
}

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  testWidgets('a reader of everyone\'s reservations sees the rest of today, each with its person, time and status', (
    tester,
  ) async {
    await _overview(tester);
    final card = find.byKey(const ValueKey('overview-today-bookings'));
    await tester.ensureVisible(card);
    expect(find.byKey(const ValueKey('overview-today')), findsOneWidget);
    final next = find.byKey(const ValueKey('overview-today-booking-next'));
    expect(next, findsOneWidget);
    expect(find.descendant(of: next, matching: find.text('Ana')), findsOneWidget);
    expect(
      find.descendant(of: next, matching: find.textContaining(en.myReservationsStatusReserved)),
      findsOneWidget,
    );
    // A booking already over is not "the rest of today".
    expect(find.byKey(const ValueKey('overview-today-booking-done')), findsNothing);
  });

  testWidgets('Places in use now stands beside the bookings, and says when the plan has none', (tester) async {
    await _overview(tester);
    final places = find.byKey(const ValueKey('overview-today-places'));
    await tester.ensureVisible(places);
    expect(places, findsOneWidget);
    // The test business's plan here has no levels: nothing to count, said in words.
    expect(find.byKey(const ValueKey('overview-today-places-none')), findsOneWidget);
    expect(find.byKey(const ValueKey('overview-today-places-plan')), findsOneWidget);
  });

  testWidgets('without the right to everyone\'s reservations there is no Today', (tester) async {
    await _overview(
      tester,
      rights: WorkspacePermission.values.toSet()..remove(WorkspacePermission.manageReservations),
    );
    expect(find.byKey(const ValueKey('overview-today')), findsNothing);
    expect(find.byKey(const ValueKey('overview-today-bookings')), findsNothing);
  });

  testWidgets('a business without places shows no Today', (tester) async {
    await _overview(
      tester,
      features: WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.placeBooking),
    );
    expect(find.byKey(const ValueKey('overview-today')), findsNothing);
  });

  testWidgets('a failed read of the day says so with Try again, never an empty day', (tester) async {
    await _overview(tester, bookings: () => Future.error(StateError('the day could not be read')));
    final card = find.byKey(const ValueKey('overview-today-bookings'));
    await tester.ensureVisible(card);
    expect(find.descendant(of: card, matching: find.text(en.commonRetry)), findsOneWidget);
    expect(find.byKey(const ValueKey('overview-today-bookings-none')), findsNothing);
  });
}
