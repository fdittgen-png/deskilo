// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The place of a class room: a meeting room is offered beside the floors, the rooms and the tables, and a chair and a parking
// space are not. The room keeps the meeting room as the place it is, and the store refuses a chair as the server does.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/presentation/widgets/session_room_place_field.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/plan_places.dart';

const PlaceRef _meeting = (kind: 'seat', id: 'st-meeting');

/// The plan of one site with a meeting room at its table, beside a chair.
final _plan = PlanPlaces([
  ...oneSite.all,
  const PlanPlace(
    kind: PlaceKind.seat,
    id: 'st-meeting',
    name: 'Blue room',
    path: 'Ground floor › Studio › Big table › Blue room',
    parent: bigTable,
    isMeetingRoom: true,
  ),
]);

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  testWidgets('a meeting room may be the place of a class room, a chair may not', (tester) async {
    RoomPlace? chosen;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [planPlacesOfTest(_plan)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) =>
                    SessionRoomPlaceField(place: () => chosen, onChanged: (p) => setState(() => chosen = p)),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final key in ['session-room-place', 'place-fold-o-studio', 'place-fold-d-big']) {
      expect(_key(key), findsOneWidget, reason: key);
      await tester.ensureVisible(_key(key));
      await tester.tap(_key(key));
      await tester.pumpAndSettle();
    }
    expect(find.text('Seat 1'), findsNothing);
    expect(find.text(AppLocalizationsEn().reserveMeetingRoom), findsOneWidget, reason: 'the line says what it is');
    await tester.ensureVisible(_key('session-room-place-seat-st-meeting'));
    await tester.tap(_key('session-room-place-seat-st-meeting'));
    await tester.pumpAndSettle();
    expect(chosen, _meeting);
    expect(find.text('Ground floor › Studio › Big table › Blue room'), findsOneWidget);
  });

  test('the store keeps a meeting room and refuses a chair and a place that is not on the plan', () async {
    final kept = InMemorySessionResources(offered: (_, _) async => true, plan: () async => _plan);
    RoomDraft draft(String name, PlaceRef place) => (name: name, kind: '', capacity: 4, place: place);
    expect((await kept.saveRoom('ws', draft('Blue', _meeting))).place, _meeting);
    for (final (place, reason) in [(seat1, 'place_seat'), ((kind: 'office', id: 'gone'), 'place_unknown')]) {
      await expectLater(
        kept.saveRoom('ws', draft(reason, place)),
        throwsA(isA<PostgrestException>().having((e) => (e.code, e.details), 'refusal', (DkCode.dko01, reason))),
      );
    }
  });
}
