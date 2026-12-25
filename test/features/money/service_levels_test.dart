// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The levels offered for a class: one of each, letter case and blanks aside, in the spelling most services use; and which
// service lacks a room of its kind.
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/service_levels.dart';
import 'package:deskilo/features/money/domain/service_room_kinds.dart';
import 'package:flutter_test/flutter_test.dart';

ServiceItem _at(String level, {bool active = true}) => ServiceItem(
      id: '$level-$active',
      workspaceId: 'ws-1',
      name: 'Yoga',
      priceCents: 1500,
      active: active,
      session: ServiceSessionFacts(offeredAs: ServiceOffer.klass, level: level),
    );

void main() {
  test('one level of each, in the spelling used most', () {
    expect(levelsInUse([_at('beginners'), _at('Beginners'), _at(' Beginners '), _at('Open'), _at(''), _at('Old', active: false)]),
        ['Beginners', 'Open']);
  });

  test('a room in use has the kind whatever the letters, and a service that asks for none lacks none', () {
    const kinds = (listed: ['Studio', 'Pool'], inUse: {'Studio'});
    ServiceSessionFacts facts(ServiceOffer offer, String kind, {ServiceDelivery? delivery}) =>
        ServiceSessionFacts(offeredAs: offer, roomKind: kind, delivery: delivery);
    expect(roomKindUnmet(facts(ServiceOffer.appointment, 'studio '), kinds), isNull);
    expect(roomKindUnmet(facts(ServiceOffer.appointment, ''), kinds), isNull);
    expect(roomKindUnmet(facts(ServiceOffer.appointment, 'Pool'), kinds), RoomKindUnmet.appointment);
    expect(roomKindUnmet(facts(ServiceOffer.course, 'Pool'), kinds), RoomKindUnmet.klass);
    expect(roomKindUnmet(facts(ServiceOffer.klass, 'Pool', delivery: ServiceDelivery.online), kinds), isNull);
  });
}
