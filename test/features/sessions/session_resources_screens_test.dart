// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the rooms and the practitioners, edited from Master data while the sessions are on: a room is added
// with its kind and capacity, a nameless one or one beyond the capacity bound is refused under its field and nothing is
// stored, a room is retired and brought back; a practitioner gives only services offered as a session, and with none offered
// the sheet says where to offer one. Both fit a phone.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/core/places/plan_places_provider.dart';
import 'package:deskilo/core/ui/ask_text_dialog.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/presentation/widgets/session_room_kind_field.dart';
import 'package:deskilo/features/sessions/presentation/widgets/session_room_place_field.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/plan_places.dart';

const _phone = Size(390, 844);

Future<(DemoMoney, InMemorySessionResources)> _pump(WidgetTester tester, String route,
    {Size size = const Size(800, 1400),
    List<Override> extra = const [],
    List<RoomPlaceClash> Function(String workspaceId, SessionRoom room)? clashes,
    bool retry = true}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  final resources = InMemorySessionResources(
    offered: (ws, id) async =>
        (await money.commercialTerms.fetchServices(ws, includeInactive: true)).any((s) => s.id == id && s.session.offered),
    clashes: clashes,
  );
  await tester.pumpWidget(
    ProviderScope(
      // A read that fails stays failed until Try again, when a test asks so.
      retry: retry ? null : (_, _) => null,
      overrides: [
        ...standardTestOverrides(money: money, sessionResources: resources),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
        ...extra,
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route));
  await tester.pumpAndSettle();
  return (money, resources);
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// A sheet or a menu opening: a few bounded frames (#4690).
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<String> _offeredService(DemoMoney money, String name) async {
  final made = await money.commercialTerms.createService('ws-1', name: name, priceCents: 1500,
      details: const ServiceDetails(durationMinutes: 60));
  await money.commercialTerms.updateService(made,
      const ServiceChange(session: ServiceSessionFacts(offeredAs: ServiceOffer.klass, usualCapacity: 12)));
  return made.id;
}

/// Makes the kind [name] in the open sheet of a room: the last choice of the list, and its name.
Future<void> _newKind(WidgetTester tester, String name) async {
  await _tap(tester, _key('session-room-kind'));
  await tester.tap(_key('session-room-kind-new').last);
  await _frames(tester);
  expect(find.byType(AskTextDialog), findsOneWidget);
  await tester.enterText(_key('ask-text-field'), name);
  await tester.pump();
  await tester.tap(_key('ask-text-save'));
  await _frames(tester);
}

/// A floor with a room, a table and a seat.
final _plan = planOf(const [
  (PlaceKind.level, 'lv-1', 'Ground floor', null),
  (PlaceKind.office, 'of-1', 'Salle Lumière', (kind: 'level', id: 'lv-1')),
  (PlaceKind.desk, 'dk-1', 'Big table', (kind: 'office', id: 'of-1')),
  (PlaceKind.seat, 'st-1', 'Seat 1', (kind: 'desk', id: 'dk-1')),
]);

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('a room takes its kind from the list, at ${width.toInt()} px', (tester) async {
      final (_, resources) = await _pump(tester, '/sessions/rooms', size: Size(width, 900));
      await resources.saveRoom('ws-1', (name: 'Studio A', kind: 'Studio', capacity: 14, place: null));
      await _tap(tester, _key('session-room-add'));
      await tester.enterText(_key('session-room-name'), 'Studio B');
      expect(find.text('No kind'), findsWidgets, reason: 'a room has no kind until one is chosen');
      await _tap(tester, _key('session-room-kind'));
      await tester.tap(find.text('Studio').last);
      await _frames(tester);
      await _tap(tester, _key('session-room-save'));
      expect(tester.takeException(), isNull);
      expect([for (final r in await resources.rooms('ws-1')) r.kind], ['Studio', 'Studio']);
    });
  }

  testWidgets('a new kind written in another way is the one there is', (tester) async {
    final (_, resources) = await _pump(tester, '/sessions/rooms');
    await resources.saveRoom('ws-1', (name: 'Studio A', kind: 'Studio', capacity: 14, place: null));
    await _tap(tester, _key('session-room-add'));
    await tester.enterText(_key('session-room-name'), 'Studio B');
    await _newKind(tester, 'studio ');
    await _tap(tester, _key('session-room-save'));
    expect((await resources.rooms('ws-1')).last.kind, 'Studio');
    expect(await resources.roomKinds('ws-1'), ['Studio']);
  });

  testWidgets('a failed read of the kinds is said with Try again, and the room keeps its kind', (tester) async {
    var fail = true;
    final (_, resources) = await _pump(tester, '/sessions/rooms', retry: false, extra: [
      sessionRoomKindsProvider.overrideWith((ref, ws) async => fail ? throw StateError('kinds unreachable') : const ['Studio', 'Pool']),
    ]);
    final held = await resources.saveRoom('ws-1', (name: 'Studio A', kind: 'Studio', capacity: 8, place: null));
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).invalidate(sessionRoomsProvider('ws-1'));
    await _frames(tester);
    await _tap(tester, _key('session-room-open-${held.id}'));
    expect(find.byType(SessionRoomKindField), findsOneWidget);
    expect(_key('session-room-kinds-retry'), findsOneWidget);
    expect(_key('session-room-kind'), findsNothing);
    await _tap(tester, _key('session-room-save'));
    expect((await resources.rooms('ws-1')).single.kind, 'Studio', reason: 'a read that failed changes nothing of the room');

    await _tap(tester, _key('session-room-open-${held.id}'));
    fail = false;
    await _tap(tester, _key('session-room-kinds-retry'));
    expect(_key('session-room-kind'), findsOneWidget);
  });

  testWidgets('rooms reflow from a phone list to a desk grid and back', (tester) async {
    await _pump(tester, '/sessions/rooms', size: _phone);
    for (final name in ['North studio', 'South studio']) {
      await _tap(tester, _key('session-room-add'));
      await tester.enterText(_key('session-room-name'), name);
      await _tap(tester, _key('session-room-save'));
    }

    Offset position(String name) => tester.getTopLeft(find.text(name));
    for (final size in [_phone, const Size(1600, 960), _phone]) {
      tester.view.physicalSize = size;
      await _frames(tester);
      expect(tester.takeException(), isNull);
      final north = position('North studio');
      final south = position('South studio');
      if (size == _phone) {
        expect(north.dx, south.dx);
        expect(north.dy, isNot(south.dy));
      } else {
        expect(north.dy, south.dy);
        expect(north.dx, isNot(south.dx));
      }
    }
  });

  testWidgets('a room is added with its kind and capacity, retired and brought back', (tester) async {
    final (_, resources) = await _pump(tester, '/sessions/rooms');
    expect(_key('session-rooms-none'), findsOneWidget);
    await tester.tap(_key('session-room-add'));
    await tester.pumpAndSettle();
    await tester.enterText(_key('session-room-name'), 'Studio A');
    await _newKind(tester, 'Studio');
    await tester.enterText(_key('session-room-capacity'), '14');
    await _tap(tester, _key('session-room-save'));
    final rooms = await resources.rooms('ws-1');
    expect(rooms.single.name, 'Studio A');
    expect(rooms.single.capacity, 14);
    expect(find.text('Studio · 14 people'), findsOneWidget);

    await tester.tap(_key('session-room-retire-${rooms.single.id}'));
    await tester.pumpAndSettle();
    expect((await resources.rooms('ws-1')).single.retired, isTrue);
    await _tap(tester, _key('session-room-restore-${rooms.single.id}'));
    expect((await resources.rooms('ws-1')).single.retired, isFalse);
  });

  // #4722 -- the owner's report: on the web, clicking a class room several times opened its sheet several times
  testWidgets('clicking a class room twice opens its sheet once', (tester) async {
    final (_, resources) = await _pump(tester, '/sessions/rooms');
    await tester.tap(_key('session-room-add'));
    await tester.pumpAndSettle();
    await tester.enterText(_key('session-room-name'), 'Studio A');
    await _tap(tester, _key('session-room-save'));
    final room = (await resources.rooms('ws-1')).single;
    final tile = _key('session-room-open-${room.id}');
    await tester.tap(tile);
    await tester.tap(tile, warnIfMissed: false);
    await _frames(tester);
    expect(_key('session-room-save'), findsOneWidget);
    expect(find.text('Studio A'), findsWidgets);
  });

  // #4690 -- a room is a place of the floor plan: chosen in its sheet, said to keep classes and bookings apart, stored
  testWidgets('a room is given its place on the floor plan, and the sheet says what that means', (tester) async {
    final (_, resources) = await _pump(tester, '/sessions/rooms', extra: [
      planPlacesOfTest(_plan),
    ]);
    await tester.tap(_key('session-room-add'));
    await _frames(tester);
    await tester.enterText(_key('session-room-name'), 'Studio Lumière');
    expect(_key('session-room-place-notice'), findsNothing);
    await _tap(tester, _key('session-room-place'));
    // the owner's rule (1112): a class room is an office, a table or a level, never a seat
    expect(_key('session-room-place-level-lv-1'), findsOneWidget);
    await _tap(tester, _key('place-fold-of-1'));
    expect(_key('session-room-place-desk-dk-1'), findsOneWidget);
    expect(find.text('Seat 1'), findsNothing);
    await _tap(tester, _key('session-room-place-office-of-1'));
    expect(find.text('Ground floor › Salle Lumière'), findsOneWidget);
    expect(_key('session-room-place-notice'), findsOneWidget);
    await _tap(tester, _key('session-room-save'));
    final room = (await resources.rooms('ws-1')).single;
    expect(room.place, (kind: 'office', id: 'of-1'));
  });

  // #5150 -- a failed read of the places is said in the sheet with Try again, never shown as "no places"; the room
  // keeps its place, and Try again brings the choice back.
  testWidgets('a failed read of the places is shown with Try again, and the room keeps its place', (tester) async {
    var fail = true;
    final (_, resources) = await _pump(tester, '/sessions/rooms', retry: false, extra: [
      planPlacesProvider.overrideWith((ref) async => fail ? throw StateError('places unreachable') : _plan),
    ]);
    final held = await resources.saveRoom('ws-1', (name: 'Studio A', kind: '', capacity: 8, place: (kind: 'office', id: 'of-1')));
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).invalidate(sessionRoomsProvider('ws-1'));
    await _frames(tester);
    await _tap(tester, _key('session-room-open-${held.id}'));
    expect(find.byType(SessionRoomPlaceField), findsOneWidget, reason: 'the place of the room is asked inside its sheet');
    expect(_key('read-failure'), findsOneWidget);
    expect(_key('session-room-places-retry'), findsOneWidget);
    expect(_key('session-room-place'), findsNothing);
    await _tap(tester, _key('session-room-save'));
    final kept = (await resources.rooms('ws-1')).single;
    expect(kept.place, (kind: 'office', id: 'of-1'), reason: 'a read that failed changes nothing of the room');

    await _tap(tester, _key('session-room-open-${held.id}'));
    fail = false;
    await _tap(tester, _key('session-room-places-retry'));
    expect(_key('read-failure'), findsNothing);
    expect(_key('session-room-place'), findsOneWidget);
    expect(find.text('Ground floor › Salle Lumière'), findsOneWidget, reason: 'the room opens with the place it has');
    expect(_key('session-room-place-notice'), findsOneWidget);
    await _tap(tester, _key('session-room-place'));
    await _tap(tester, _key('session-room-place-none'));
    expect(_key('session-room-place-notice'), findsNothing);
    await _tap(tester, _key('session-room-save'));
    expect((await resources.rooms('ws-1')).single.place, isNull);
  });

  testWidgets('#4719 a room is given an office booked during its classes: it is saved, and the booking is listed under it',
      (tester) async {
    final (_, resources) = await _pump(tester, '/sessions/rooms', extra: [
      planPlacesOfTest(_plan),
    ], clashes: (ws, room) => [
      if (room.place?.id == 'of-1')
        RoomPlaceClash(
          reservationId: 'res-9',
          person: 'Bruno Kessler',
          place: 'Seat 1',
          startsAt: DateTime.utc(2030, 3, 5, 9),
          endsAt: DateTime.utc(2030, 3, 5, 10),
          className: 'Yoga',
          classStartsAt: DateTime.utc(2030, 3, 5, 9, 30),
        ),
      if (room.place?.id == 'of-1')
        RoomPlaceClash(
          reservationId: 'res-9',
          person: 'Bruno Kessler',
          place: 'Seat 2',
          startsAt: DateTime.utc(2030, 3, 6, 9),
          endsAt: DateTime.utc(2030, 3, 6, 10),
          className: '',
          classStartsAt: DateTime.utc(2030, 3, 6, 9, 30),
        ),
    ]);
    await tester.tap(_key('session-room-add'));
    await _frames(tester);
    await tester.enterText(_key('session-room-name'), 'Studio Lumière');
    await _tap(tester, _key('session-room-place'));
    await _tap(tester, _key('session-room-place-office-of-1'));
    await _tap(tester, _key('session-room-save'));

    final room = (await resources.rooms('ws-1')).single;
    expect(room.place, (kind: 'office', id: 'of-1'), reason: 'saved although a seat in it is booked during a class');
    expect(_key('session-room-clashes-${room.id}'), findsOneWidget);
    expect(find.text('2 bookings meet its classes or reservations'), findsOneWidget);
    expect(find.text('Bruno Kessler · Seat 1'), findsOneWidget);
    expect(find.textContaining('during Yoga'), findsOneWidget);
    expect(find.textContaining('while the room is reserved'), findsOneWidget, reason: 'a reservation has no class to name');
    expect(_key('session-room-clash-${room.id}-res-9'), findsOneWidget, reason: 'each booking opens where it is moved');
  });

  testWidgets('a nameless room, or one beyond the capacity bound, is refused under its field and nothing is stored',
      (tester) async {
    final (_, resources) = await _pump(tester, '/sessions/rooms');
    await tester.tap(_key('session-room-add'));
    await tester.pumpAndSettle();
    await tester.enterText(_key('session-room-capacity'), '${SessionResourceLimits.maxCapacity + 1}');
    await _tap(tester, _key('session-room-save'));
    expect(find.text('Give it a name.'), findsOneWidget);
    expect(find.text('A capacity from 1 to ${SessionResourceLimits.maxCapacity}.'), findsOneWidget);
    expect(await resources.rooms('ws-1'), isEmpty);
  });

  testWidgets('with no service offered as a session, the practitioner sheet says where to offer one', (tester) async {
    await _pump(tester, '/sessions/practitioners');
    await tester.tap(_key('session-practitioner-add'));
    await tester.pumpAndSettle();
    expect(_key('session-practitioner-no-services'), findsOneWidget);
  });

  testWidgets('a practitioner gives a service offered as a session, on a phone', (tester) async {
    final (money, resources) = await _pump(tester, '/sessions/practitioners', size: _phone);
    final yoga = await _offeredService(money, 'Yoga');
    await tester.tap(_key('session-practitioner-add'));
    await tester.pumpAndSettle();
    await tester.enterText(_key('session-practitioner-name'), 'Ana');
    await _tap(tester, _key('session-practitioner-service-$yoga'));
    await _tap(tester, _key('session-practitioner-save'));
    final ana = (await resources.practitioners('ws-1')).single;
    expect(ana.displayName, 'Ana');
    expect(ana.serviceIds, {yoga});
    expect(ana.publicConsent, isFalse, reason: 'consent is the practitioner\'s own');
    expect(find.text('1 service'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the minutes between two places are kept, and more than four hours are refused in the sheet', (tester) async {
    final (_, resources) = await _pump(tester, '/sessions/practitioners', size: _phone);
    await _tap(tester, _key('session-practitioner-add'));
    await tester.enterText(_key('session-practitioner-name'), 'Ana');
    await tester.enterText(_key('session-practitioner-travel'), '241');
    await _tap(tester, _key('session-practitioner-save'));
    expect(find.text('Enter 0 to 240 minutes.'), findsOneWidget);
    expect(await resources.practitioners('ws-1'), isEmpty);
    await tester.enterText(_key('session-practitioner-travel'), '45');
    await _tap(tester, _key('session-practitioner-save'));
    expect((await resources.practitioners('ws-1')).single.travelMinutes, 45);
    expect(tester.takeException(), isNull);
  });

  testWidgets('#4794 practitioners reflow from a phone list to a desk grid and back', (tester) async {
    await _pump(tester, '/sessions/practitioners', size: _phone);
    for (final name in ['Ana', 'Bea']) {
      await _tap(tester, _key('session-practitioner-add'));
      await tester.enterText(_key('session-practitioner-name'), name);
      await _tap(tester, _key('session-practitioner-save'));
    }

    Offset position(String name) => tester.getTopLeft(find.text(name));
    for (final size in [_phone, const Size(1600, 960), _phone]) {
      tester.view.physicalSize = size;
      await _frames(tester);
      expect(tester.takeException(), isNull);
      final ana = position('Ana');
      final bea = position('Bea');
      if (size == _phone) {
        expect(ana.dx, bea.dx);
        expect(ana.dy, isNot(bea.dy));
      } else {
        expect(ana.dy, bea.dy);
        expect(ana.dx, isNot(bea.dx));
      }
    }
  });
}
