// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 1b -- the Demo's classes on placed rooms come from its own plan: a class in a room placed on the floor plan
// holds that place for its hours, under its name; a class in a room without a place, or one that does not take place,
// holds nothing.
import 'package:deskilo/app/plan_place_class_spans.dart';
import 'package:deskilo/core/places/place_class_span.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:flutter_test/flutter_test.dart';

PlannedSession _class(
  String id,
  String? room, {
  PlannedSessionState state = PlannedSessionState.scheduled,
}) => PlannedSession(
  id: id,
  serviceId: 'yoga',
  serviceName: 'Yoga',
  practitionerId: 'ines',
  startsAt: DateTime.utc(2030, 3, 5, 9),
  endsAt: DateTime.utc(2030, 3, 5, 10),
  capacity: 12,
  roomId: room,
  state: state,
);

void main() {
  test('a class in a placed room holds its place for its hours; the others hold nothing', () async {
    final reader = PlanPlaceClassSpans(
      sessions: (ws, from, to) async => [
        _class('s1', 'studio'),
        _class('s2', 'cabin'),
        _class('s3', 'studio', state: PlannedSessionState.cancelled),
        _class('s4', null),
      ],
      rooms: (ws) async => const [
        SessionRoom(
          id: 'studio',
          name: 'Studio Lumière',
          place: (kind: 'office', id: 'demo-office-studio'),
        ),
        SessionRoom(id: 'cabin', name: 'Cabine 2'),
      ],
    );
    final spans = await reader.spans(
      'ws-1',
      from: DateTime.utc(2030, 3, 5),
      to: DateTime.utc(2030, 3, 6),
    );
    expect(spans, hasLength(1));
    expect(spans.single.placeKind, PlaceKind.office);
    expect(spans.single.placeId, 'demo-office-studio');
    expect(spans.single.title, 'Yoga');
    expect(spans.single.startsAt, DateTime.utc(2030, 3, 5, 9));
    expect(spans.single.endsAt, DateTime.utc(2030, 3, 5, 10));
  });
}
