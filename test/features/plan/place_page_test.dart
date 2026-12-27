// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of a place, through the real app with the Demo's reference business: what a place is used for, by whoever looks on,
// what comes next in it, and the ways to it and from it.
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/core/navigation/place_seams.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/core/places/plan_places_provider.dart';
import 'package:deskilo/features/plan/presentation/screens/place_page.dart';
import 'package:deskilo/features/reservations/presentation/widgets/rent_out_place_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/place_page_host.dart';
import '../../helpers/pump_app.dart';

final _studio = Routes.place('office', DemoSpace.studio);

void main() {
  testWidgets('a room used for bookings, classes and goods names all three, and a member sees no costs', (tester) async {
    await openPlaceDemo(tester, _studio);
    for (final use in ['booked', 'classes', 'goods', 'lease']) {
      expect(placeUse(use), findsOneWidget, reason: use);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await openPlaceDemo(tester, _studio, persona: DemoPersona.member);
    expect(placeUse('booked'), findsOneWidget);
    for (final use in ['costs', 'lease', 'rentedOut', 'till', 'goods', 'classes']) {
      expect(placeUse(use), findsNothing, reason: use);
    }
  });

  testWidgets('the studio says how it stands, line by line, and what is next in it', (tester) async {
    await openPlaceDemo(tester, _studio);
    Finder said(String use, String words) => find.descendant(of: placeUse(use), matching: find.textContaining(words));
    expect(said('booked', 'this week'), findsOneWidget);
    expect(said('classes', 'places'), findsOneWidget);
    expect(said('goods', 'cupboard'), findsOneWidget);
    expect(said('lease', '4 rue de la Foire'), findsOneWidget);
    expect(find.textContaining('SCI Les Remparts'), findsNothing, reason: 'whose house it is stays on the lease');
    expect(find.textContaining('€'), findsNothing, reason: 'no line names money');
    expect(keyed('place-next-'), findsWidgets);
  });

  testWidgets('each line leads to its own page and the way down to the page of each place', (tester) async {
    await openPlaceDemo(tester, _studio);
    for (final (use, path) in [('booked', '/calendar'), ('classes', '/sessions/rooms'), ('goods', '/stock/places')]) {
      await pressOnPlace(tester, placeUse(use));
      expect(placeAddress(tester), path, reason: use);
      await goToPlace(tester, _studio);
    }
    await pressOnPlace(tester, keyed('place-up-').last);
    expect(placeAddress(tester), startsWith('/place/level/'));
  });

  testWidgets('a place that is gone, a chair and a kind nobody knows are said in the same words, without a name', (tester) async {
    final app = await openPlaceDemo(tester, Routes.place('office', 'gone'));
    final none = find.byKey(const ValueKey('place-page-none'));
    expect(none, findsOneWidget);
    final words = tester.widgetList<Text>(find.descendant(of: none, matching: find.byType(Text))).map((t) => t.data).toList();
    final plan = await app.read(planPlacesProvider.future);
    final chair = plan.all.firstWhere((p) => p.kind == PlaceKind.seat && !p.isMeetingRoom);
    for (final to in [Routes.place('seat', chair.id), Routes.place('cellar', 'x')]) {
      await goToPlace(tester, to);
      expect(tester.widgetList<Text>(find.descendant(of: none, matching: find.byType(Text))).map((t) => t.data), words);
      expect(find.text(chair.name), findsNothing);
    }
  });

  testWidgets('each form opens with the studio filled in, and Escape asks before typed work goes', (tester) async {
    await openPlaceDemo(tester, _studio);
    Future<void> press(String add) => pressOnPlace(tester, find.byKey(ValueKey('place-add-$add')));
    Future<void> escape() => escapeFromPlace(tester);

    // the studio is a class room and has a lease already: both lead there
    await press('classes');
    final name = find.descendant(of: find.byKey(const ValueKey('session-room-name')), matching: find.byType(EditableText));
    expect(tester.widget<EditableText>(name).controller.text, isNotEmpty);
    await escape();
    await press('lease');
    expect(find.textContaining('4 rue de la Foire'), findsWidgets);
    expect(find.byKey(const ValueKey('lease-add')), findsNothing);
    await escape();
    await press('costs');
    expect(find.byKey(const ValueKey('allocation-category')), findsOneWidget);
    expect(find.textContaining('Studio'), findsWidgets);
    await escape();
    await press('rental');
    expect(find.descendant(of: find.byType(RentOutPlaceField), matching: find.textContaining('Studio')), findsWidgets);
    await escape();
    await press('goods');
    final field = find.byKey(const ValueKey('stock-place-stands-field'));
    expect(find.descendant(of: field, matching: find.textContaining('Studio')), findsWidgets);
    await tester.enterText(find.byKey(const ValueKey('stock-place-name')), 'Shelf');
    await tester.pump();
    await escape();
    expect(find.byType(AlertDialog), findsOneWidget, reason: 'the typed work is asked about');
    expect(field, findsOneWidget, reason: 'and not dropped');
  });

  testWidgets('what lies in a place counts, and what covers it from above is said with its name', (tester) async {
    final app = await openPlaceDemo(tester, _studio);
    final plan = await app.read(planPlacesProvider.future);
    final studio = plan[(kind: 'office', id: DemoSpace.studio)]!;
    // the floor counts the class room and the cupboard of the studio in it
    await goToPlace(tester, Routes.place(studio.parent!.kind, studio.parent!.id));
    for (final use in ['booked', 'classes', 'goods', 'lease']) {
      expect(placeUse(use), findsOneWidget, reason: use);
    }
    // a table of the studio is covered by what is made for the whole studio
    final table = plan.inside(studio).firstWhere((p) => p.kind == PlaceKind.desk);
    await goToPlace(tester, Routes.place('desk', table.id));
    for (final use in ['classes', 'lease']) {
      expect(find.descendant(of: placeUse(use), matching: find.textContaining('(for ${studio.name})')), findsOneWidget, reason: use);
    }
    expect(placeUse('goods'), findsNothing, reason: 'the cupboard stands in the studio, not on the table');
  });

  testWidgets('the page follows when somebody with other rights looks on', (tester) async {
    await openPlaceDemo(tester, _studio);
    expect(placeUse('lease'), findsOneWidget);
    await viewPlaceAs(tester, DemoPersona.member);
    await goToPlace(tester, _studio);
    expect(placeUse('booked'), findsOneWidget);
    for (final use in ['lease', 'goods', 'classes']) {
      expect(placeUse(use), findsNothing, reason: use);
    }
    expect(keyed('place-add-'), findsNothing);
  });

  group('with uses of its own', () {
    const floor = PlanPlace(kind: PlaceKind.level, id: 'l', name: 'Ground floor', path: 'Ground floor');
    final room = PlanPlace(
      kind: PlaceKind.office,
      id: 'o',
      name: 'Quiet room',
      path: 'Ground floor › Quiet room',
      parent: floor.ref,
    );

    /// A use that says [words], fails while [fails] says so, or is not there.
    PlaceUse use(String? words, {bool Function()? fails}) {
      final said = FutureProvider.autoDispose.family<PlaceUseSaid?, PlaceRef>((ref, place) async {
        if (fails?.call() ?? false) throw StateError('no connection');
        return words == null ? null : PlaceUseSaid(text: (_) => words, open: (_, _) {});
      }, retry: (_, _) => null);
      return PlaceUse(said: said.call, again: (ref) => ref.invalidate(said));
    }

    Future<void> pump(WidgetTester tester, Map<PlaceUseKind, PlaceUse> uses, {Locale? locale}) async {
      await pumpApp(
        tester,
        PlacePage(place: room.ref),
        locale: locale,
        overrides: [
          planPlacesProvider.overrideWith((ref) async => PlanPlaces([floor, room])),
          placeUsesProvider.overrideWithValue(uses),
        ],
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a line that fails says so by itself, the others stay, and it can be read again', (tester) async {
      var fails = true;
      await pump(tester, {
        PlaceUseKind.booked: use('3 bookings this week'),
        PlaceUseKind.goods: use('Cupboard', fails: () => fails),
      });
      expect(find.text('3 bookings this week'), findsOneWidget);
      final again = find.byKey(const ValueKey('place-use-again-goods'));
      expect(again, findsOneWidget);
      fails = false;
      await pressOnPlace(tester, again);
      expect(again, findsNothing);
      expect(find.text('Cupboard'), findsOneWidget);
    });

    testWidgets('a place without a use this person may read is not called unused', (tester) async {
      await pump(tester, {PlaceUseKind.goods: use(null)});
      expect(find.byKey(const ValueKey('place-page-nothing')), findsOneWidget);
      expect(find.text('Goods kept here'), findsNothing);
      expect(find.text('What is next here'), findsNothing);
      expect(find.text('Use it for something else too'), findsNothing);
    });

    for (final width in [390.0, 768.0, 1440.0]) {
      testWidgets('at $width px, in German and at twice the size, everything can be read and reached', (tester) async {
        tester.view.physicalSize = Size(width, 1600);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pump(
          tester,
          {for (final kind in PlaceUseKind.values) kind: use('12 Buchungen in dieser Woche (für Erdgeschoss)')},
          locale: const Locale('de'),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Wofür er genutzt wird'), findsOneWidget);
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      });
    }
  });
}
