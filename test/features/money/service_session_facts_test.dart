// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- how a service is offered as a session, read from its row and written back: an unknown offer or delivery
// from a newer server reads as unknown and is never written; a service not offered writes none of the session columns.
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a class with its capacity, level, room kind and delivery reads and writes back', () {
    final facts = ServiceSessionFacts.fromRow(const {
      'offered_as': 'class', 'usual_capacity': 12, 'level': 'Beginners', 'room_kind': 'yoga', 'delivery': 'on_site',
    });
    expect(facts.offeredAs, ServiceOffer.klass);
    expect(facts.delivery, ServiceDelivery.onSite);
    expect(facts.toRow(), {
      'offered_as': 'class', 'usual_capacity': 12, 'level': 'Beginners', 'room_kind': 'yoga', 'delivery': 'on_site',
    });
  });

  test('a service not offered as a session reads as none and clears the columns', () {
    final facts = ServiceSessionFacts.fromRow(const {'offered_as': null});
    expect(facts, ServiceSessionFacts.none);
    expect(facts.offered, isFalse);
    expect(const ServiceSessionFacts(level: 'x', usualCapacity: 3).toRow(),
        {'offered_as': null, 'usual_capacity': null, 'level': null, 'room_kind': null, 'delivery': null});
  });

  test('an offer or a delivery a newer server sends reads as unknown and is never written back', () {
    final facts = ServiceSessionFacts.fromRow(const {'offered_as': 'retreat', 'delivery': 'hybrid', 'usual_capacity': 8});
    expect(facts.offeredAs, ServiceOffer.unknown);
    expect(facts.delivery, ServiceDelivery.unknown);
    final row = facts.toRow();
    expect(row.containsKey('offered_as'), isFalse);
    expect(row.containsKey('delivery'), isFalse);
    expect(row['usual_capacity'], 8);
  });
}
