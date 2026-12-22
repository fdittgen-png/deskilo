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
      // #3637 -- a class keeps no appointment times of its own
      'session_buffer_before_minutes': null, 'session_buffer_after_minutes': null, 'session_step_minutes': null, 'session_deposit_percent': null,
      // a class with no way to join of its own follows the business
      'session_join': null,
    });
  });

  test('a service not offered as a session reads as none and clears the columns', () {
    final facts = ServiceSessionFacts.fromRow(const {'offered_as': null});
    expect(facts, ServiceSessionFacts.none);
    expect(facts.offered, isFalse);
    expect(const ServiceSessionFacts(level: 'x', usualCapacity: 3).toRow(),
        {'offered_as': null, 'usual_capacity': null, 'level': null, 'room_kind': null, 'delivery': null,
         'session_buffer_before_minutes': null, 'session_buffer_after_minutes': null, 'session_step_minutes': null, 'session_deposit_percent': null,
         'session_join': null});
  });

  test('an offer or a delivery a newer server sends reads as unknown and is never written back', () {
    final facts = ServiceSessionFacts.fromRow(const {'offered_as': 'retreat', 'delivery': 'hybrid', 'usual_capacity': 8});
    expect(facts.offeredAs, ServiceOffer.unknown);
    expect(facts.delivery, ServiceDelivery.unknown);
    final row = facts.toRow();
    expect(row.containsKey('offered_as'), isFalse);
    expect(row.containsKey('delivery'), isFalse);
    expect(row['usual_capacity'], 8);
    expect(row.containsKey('session_step_minutes'), isFalse, reason: 'its own times are kept as the server has them');
  });

  // #3637 -- an appointment's buffers and step: read, written back, and a value left empty follows the business
  test('an appointment keeps its own buffers and step; an empty one follows the business', () {
    final facts = ServiceSessionFacts.fromRow(const {
      'offered_as': 'appointment', 'duration_minutes': 60, 'session_buffer_after_minutes': 15, 'session_step_minutes': 30,
    });
    expect(facts.appointment, const AppointmentTimes(bufferAfter: 15, step: 30));
    expect(facts.toRow(), containsPair('session_buffer_after_minutes', 15));
    expect(facts.toRow(), containsPair('session_buffer_before_minutes', null));
    expect(facts.toRow(), containsPair('session_step_minutes', 30));
  });

  test('times outside the bounds the server keeps are not valid', () {
    expect(const AppointmentTimes(bufferBefore: 0, bufferAfter: 240, step: 5).valid, isTrue);
    expect(const AppointmentTimes(bufferAfter: 241).valid, isFalse);
    expect(const AppointmentTimes(step: 4).valid, isFalse);
    expect(AppointmentTimes.business.valid, isTrue);
  });

  // a class or a course is joined as the business sets it, by booking, or on request; an appointment always books
  test('a class keeps its way to join; an appointment writes none; a way a newer server names is kept', () {
    final klass = ServiceSessionFacts.fromRow(const {'offered_as': 'class', 'session_join': 'request'});
    expect(klass.join, ServiceJoin.request);
    expect(klass.toRow(), containsPair('session_join', 'request'));
    final course = ServiceSessionFacts.fromRow(const {'offered_as': 'course', 'session_join': 'direct'});
    expect(course.toRow(), containsPair('session_join', 'direct'));
    final appointment = ServiceSessionFacts.fromRow(const {'offered_as': 'appointment', 'session_join': 'request'});
    expect(appointment.toRow(), containsPair('session_join', null), reason: 'an appointment is a time picked, never requested');
    final newer = ServiceSessionFacts.fromRow(const {'offered_as': 'class', 'session_join': 'invitation'});
    expect(newer.join, ServiceJoin.unknown);
    expect(newer.toRow().containsKey('session_join'), isFalse);
  });
}
