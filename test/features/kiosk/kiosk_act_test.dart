// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 / #2603 -- what a badge does at the kiosk, how a refusal reads and
// whose booking blocks a tap, as tables on the decisions (no taps): the
// screen only maps each answer to its call and its words.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/kiosk/domain/kiosk_act.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/domain/reservation_refusal.dart';
import 'package:deskilo/features/reservations/domain/space_act.dart';
import 'package:flutter_test/flutter_test.dart';

Reservation _r(
  String id, {
  String? seat,
  String? level,
  int from = 9,
  int to = 13,
}) => Reservation(
  id: id,
  workspaceId: 'w',
  memberId: 'm-$id',
  seatId: seat,
  levelId: level,
  startsAt: DateTime(2026, 10, 22, from),
  endsAt: DateTime(2026, 10, 22, to),
  status: ReservationStatus.reserved,
);

void main() {
  group('the action sent for a badge, and what its receipt names', () {
    final table =
        <String, (KioskAction, bool, KioskAction, bool, KioskReceipt)>{
          'a check-in is a check-in': (
            KioskAction.checkIn,
            false,
            KioskAction.checkIn,
            true,
            KioskReceipt.checkIn,
          ),
          'a check-in ignores the reserve-only switch': (
            KioskAction.checkIn,
            true,
            KioskAction.checkIn,
            true,
            KioskReceipt.checkIn,
          ),
          'a reservation stays one': (
            KioskAction.reserve,
            false,
            KioskAction.reserve,
            true,
            KioskReceipt.reserve,
          ),
          'a reservation that starts now checks in at once, and says both': (
            KioskAction.reserve,
            true,
            KioskAction.checkIn,
            true,
            KioskReceipt.reserveAndCheckIn,
          ),
          'a check-out books no window': (
            KioskAction.checkOut,
            true,
            KioskAction.checkOut,
            false,
            KioskReceipt.checkOut,
          ),
        };
    for (final MapEntry(
          key: name,
          value: (asked, now, sent, window, receipt),
        )
        in table.entries) {
      test(name, () {
        final plan = kioskActPlan(asked, checkInNow: now);
        expect(plan.action, sent);
        expect(plan.booksWindow, window);
        expect(plan.receipt, receipt);
      });
    }
  });

  group('how a refusal reads', () {
    // #4156 — read once at the data boundary, the kiosk reads the same value.
    final table = <String, ReservationRefusalKind>{
      'badge not recognized': ReservationRefusalKind.badgeRejected,
      'reservation not checked in': ReservationRefusalKind.notCheckedIn,
      'that space is already reserved in that period':
          ReservationRefusalKind.spaceChainTaken,
    };
    for (final MapEntry(key: message, value: kind) in table.entries) {
      test(
        message,
        () => expect(ReservationRefusal.fromServer(message: message).kind, kind),
      );
    }
    test('an unknown badge by its code, whatever the sentence', () {
      expect(
        ReservationRefusal.fromServer(code: DkCode.dkk47, message: 'another sentence').kind,
        ReservationRefusalKind.badgeRejected,
      );
    });
  });

  group('whose booking blocks the tap', () {
    final day = [_r('a', seat: 's1'), _r('b', level: 'l1', from: 14, to: 18)];
    final start = DateTime(2026, 10, 22, 10);
    final end = DateTime(2026, 10, 22, 12);
    test('the seat holder', () {
      expect(
        blockingReservation(day, seatId: 's1', start: start, end: end)?.id,
        'a',
      );
    });
    test('another seat is free', () {
      expect(
        blockingReservation(day, seatId: 's2', start: start, end: end),
        isNull,
      );
    });
    test('the level is booked only in the afternoon', () {
      expect(
        blockingReservation(day, levelId: 'l1', start: start, end: end),
        isNull,
      );
      expect(
        blockingReservation(
          day,
          levelId: 'l1',
          start: DateTime(2026, 10, 22, 15),
          end: DateTime(2026, 10, 22, 16),
        )?.id,
        'b',
      );
    });
  });
}
