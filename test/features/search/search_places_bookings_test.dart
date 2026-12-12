// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4936 — search finds the business's places and today's bookings: a place
// by its name, with its level and kind (an electric bay says so), opened on
// Reserve's plan; a booking of today by the person's name, with its place
// and time, opened at its own address — gone to on a large window, pushed
// below large. Neither is offered without place booking, nor without the
// right (Reserve for places, everyone's reservations for bookings). On the
// desk the bar shows the search as a field at 1440 and as its icon at 1024;
// a phone keeps its bar.

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/demo/data/reservation_repository.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/plan/providers/plan_focus_controller.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/search/presentation/search_palette.dart';
import 'package:deskilo/features/search/providers/search_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

Finder _k(String key) => find.byKey(ValueKey(key));

class _Perms extends Notifier<Set<WorkspacePermission>> {
  @override
  Set<WorkspacePermission> build() => WorkspacePermission.values.toSet();
  void set(Set<WorkspacePermission> next) => state = next;
}

final _perms = NotifierProvider<_Perms, Set<WorkspacePermission>>(_Perms.new);

class _Features extends Notifier<Set<WorkspaceFeature>> {
  @override
  Set<WorkspaceFeature> build() => WorkspaceFeature.values.toSet();
  void set(Set<WorkspaceFeature> next) => state = next;
}

final _features = NotifierProvider<_Features, Set<WorkspaceFeature>>(
  _Features.new,
);

typedef _App = ({
  ProviderContainer c,
  GoRouter router,
  String seat,
  String bay,
  String level,
});

Future<_App> _pump(
  WidgetTester tester, {
  Size size = const Size(1440, 900),
  String path = '/invoices',
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final plan = FakeFloorPlanRepository()..seedSmallPlan();
  final seat = plan.seats.single;
  final bay = seat.copyWith(
    id: 'bay-1',
    name: 'P1',
    x: 20,
    resourceKind: ResourceKind.parking,
    parkingKind: ParkingKind.ev,
  );
  plan.seats.add(bay);
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {for (final f in WorkspaceFeature.values) f.name: true},
  );
  // The app names member-2 as it names every member (its own seam).
  workspace.memberNames['member-2'] = 'Ada Lovelace';
  final reservations = FakeReservationRepository()
    ..reservations.add(
      Reservation(
        id: 'b1',
        workspaceId: 'ws-1',
        memberId: 'member-2',
        seatId: seat.id,
        startsAt: kTestNow.add(const Duration(hours: 1)),
        endsAt: kTestNow.add(const Duration(hours: 3)),
        status: ReservationStatus.reserved,
      ),
    );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: workspace,
          floorPlan: plan,
          reservations: reservations,
        ),
        enabledFeaturesSyncProvider.overrideWith((ref) => ref.watch(_features)),
        myPermissionsProvider.overrideWith((ref) => ref.watch(_perms)),
        searchScopeProvider.overrideWithValue(
          (account: 'u1', server: 'https://dev', workspace: 'ws-1'),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final c = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  final router = c.read(routerProvider)..go(path);
  await tester.pumpAndSettle();
  return (
    c: c,
    router: router,
    seat: seat.id,
    bay: bay.id,
    level: plan.levels.single.id,
  );
}

Future<void> _ctrlK(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_k('search-field'), text);
  await tester.pump(searchDebounce);
  await tester.pumpAndSettle();
}

/// The text of the result [id] says.
String _said(WidgetTester tester, String id) => [
  for (final t in tester.widgetList<Text>(
    find.descendant(of: _k('search-result-$id'), matching: find.byType(Text)),
  ))
    t.data ?? '',
].join('\n');

/// The name the app gives the person who holds the booking.
Future<String> _name(_App app) async =>
    (await app.c.read(memberNamesProvider.future))['member-2']!;

/// Whether the address on screen was pushed over another one.
bool _pushed(GoRouter r) => r.routerDelegate.currentConfiguration.matches
    .any((m) => m is ImperativeRouteMatch);

void main() {
  testWidgets('a place is found by its name with its level and kind, a bay '
      'with its electric kind, and opens on Reserve\'s plan', (tester) async {
    final app = await _pump(tester);
    final focused = <PlanFocus>[];
    app.c.listen(planFocusControllerProvider, (_, f) {
      if (f != null) focused.add(f);
    });
    await _ctrlK(tester);
    await _type(tester, 'P1');
    expect(_k('search-result-place:${app.bay}'), findsOneWidget);
    expect(_said(tester, 'place:${app.bay}'), contains('Ground floor'));
    expect(_said(tester, 'place:${app.bay}'), contains('electric'));

    await _type(tester, 'A1');
    expect(_said(tester, 'place:${app.seat}'), contains('Ground floor · Seat'));
    await tester.tap(_k('search-result-place:${app.seat}'));
    await tester.pumpAndSettle();
    expect(_k('search-palette'), findsNothing);
    expect(app.router.routeInformationProvider.value.uri.path, '/reserve');
    expect(focused, hasLength(1));
    expect(focused.single.levelId, app.level);
    expect(focused.single.seatId, app.seat);
  });

  testWidgets('today\'s booking is found by the person\'s name with its place '
      'and time; on a large window it is gone to', (tester) async {
    final app = await _pump(tester);
    final name = await _name(app);
    await _ctrlK(tester);
    await _type(tester, name);
    expect(_k('search-result-booking:b1'), findsOneWidget);
    final said = _said(tester, 'booking:b1');
    expect(said, contains(name));
    expect(said, contains('Booking today · A1 · '));
    await tester.tap(_k('search-result-booking:b1'));
    await tester.pumpAndSettle();
    expect(app.router.routeInformationProvider.value.uri.path, '/res/b1');
    expect(_pushed(app.router), isFalse);
  });

  testWidgets('below large the booking\'s page is pushed over where the '
      'person was', (tester) async {
    final app = await _pump(tester, size: const Size(1024, 800));
    final name = await _name(app);
    await _ctrlK(tester);
    await _type(tester, name);
    await tester.tap(_k('search-result-booking:b1'));
    await tester.pumpAndSettle();
    expect(app.router.routeInformationProvider.value.uri.path, '/res/b1');
    expect(_pushed(app.router), isTrue);
  });

  testWidgets('places need Reserve and bookings everyone\'s reservations; '
      'neither is offered without place booking', (tester) async {
    final app = await _pump(tester);
    final name = await _name(app);
    final all = WorkspacePermission.values.toSet();
    app.c
        .read(_perms.notifier)
        .set(all.difference({WorkspacePermission.manageReservations}));
    await tester.pump();
    await _ctrlK(tester);
    await _type(tester, name);
    expect(_k('search-result-booking:b1'), findsNothing);
    await _type(tester, 'A1');
    expect(_k('search-result-place:${app.seat}'), findsOneWidget);

    app.c
        .read(_perms.notifier)
        .set(all.difference({WorkspacePermission.makeReservations}));
    await tester.pump();
    await _type(tester, 'A1');
    expect(_k('search-result-place:${app.seat}'), findsNothing);
    await _type(tester, name);
    expect(_k('search-result-booking:b1'), findsOneWidget);

    app.c.read(_perms.notifier).set(all);
    app.c
        .read(_features.notifier)
        .set(
          WorkspaceFeature.values.toSet()
            ..remove(WorkspaceFeature.placeBooking),
        );
    await tester.pump();
    await _type(tester, name);
    expect(_k('search-result-booking:b1'), findsNothing);
    await _type(tester, 'A1');
    expect(_k('search-result-place:${app.seat}'), findsNothing);
  });

  testWidgets('the desk shows the search as a field at 1440 and as its '
      'icon at 1024; a phone keeps its bar', (tester) async {
    await _pump(tester);
    expect(_k('shell-search-field'), findsOneWidget);
    expect(_k('shell-search-button'), findsNothing);
    await tester.tap(_k('shell-search-field'));
    await tester.pumpAndSettle();
    expect(_k('search-palette'), findsOneWidget);
  });

  testWidgets('at 1024 the desk shows no field: the search is its icon, on '
      'the bar or behind its overflow by the bar\'s order', (tester) async {
    await _pump(tester, size: const Size(1024, 800), path: '/members');
    expect(_k('shell-search-field'), findsNothing);
    expect(
      _k('shell-search-button').evaluate().length +
          _k('shell-overflow-button').evaluate().length,
      greaterThan(0),
    );
  });

  testWidgets('at 390 no field', (tester) async {
    await _pump(tester, size: const Size(390, 844), path: '/money');
    expect(_k('shell-search-field'), findsNothing);
  });
}
