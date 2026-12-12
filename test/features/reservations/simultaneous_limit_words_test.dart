// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4841 — the third overlapping booking was refused with "one place at a
// time" although the limit in force was 2. The count was right (the third
// booking overlaps two others); the words named 1 whatever the limit. The
// refusal now carries the limit (DETAIL `limit`, or the server's own words
// "at most N at a time"), and the sentence names it.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/booking_error_text.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/reservation_refused.dart';

/// 14 May 2026 at [hour]:00 — the issue's "tomorrow" of the Demo day.
DateTime _may14(int hour) => DateTime(2026, 5, 14, hour);

String _words(Object error) =>
    bookingErrorText(englishL10n, error, 'fallback');

void main() {
  group('the overlap refusal names the limit in force', () {
    test('limit 2: the first two pass, the third overlapping booking is '
        'refused and names 2', () async {
      final repo = FakeReservationRepository()
        ..simultaneousAllowance = 2
        ..reservations.add(
          Reservation(
            id: 'res-a3',
            workspaceId: 'ws-1',
            seatId: 'seat-a3',
            memberId: 'member-1',
            startsAt: _may14(13),
            endsAt: _may14(18),
            status: ReservationStatus.reserved,
          ),
        );
      await repo.create(
        workspaceId: 'ws-1',
        seatId: 'seat-a2',
        startsAt: _may14(10),
        endsAt: _may14(14),
      );
      expect(repo.reservations, hasLength(2), reason: 'the second passes');
      Object? error;
      try {
        await repo.create(
          workspaceId: 'ws-1',
          seatId: 'seat-a4',
          startsAt: _may14(10),
          endsAt: _may14(14),
        );
      } on ReservationRefused catch (e) {
        error = e;
      }
      expect(error, isA<ReservationRefused>());
      final refusal = (error! as ReservationRefused).refusal;
      expect(refusal.code, DkCode.dkk19);
      expect(refusal.limit, 2);
      expect(
        _words(error),
        'You may hold 2 bookings at the same time, and you already hold 2 '
        'in that period.',
      );
      expect(_words(error), isNot(contains('one place at a time')));
      expect(repo.reservations, hasLength(2), reason: 'the third never lands');
    });

    test('limit 1 still reads as one place at a time', () async {
      final repo = FakeReservationRepository()
        ..reservations.add(
          Reservation(
            id: 'res-1',
            workspaceId: 'ws-1',
            seatId: 'seat-1',
            memberId: 'member-1',
            startsAt: _may14(10),
            endsAt: _may14(14),
            status: ReservationStatus.reserved,
          ),
        );
      await expectLater(
        repo.create(
          workspaceId: 'ws-1',
          seatId: 'seat-2',
          startsAt: _may14(11),
          endsAt: _may14(12),
        ),
        throwsA(
          isA<ReservationRefused>().having(
            _words,
            'words',
            'You already have a booking in that period — one place at a time.',
          ),
        ),
      );
    });

    test('the live server: the limit in DETAIL, or in its own words', () {
      expect(
        _words(
          refused(
            message: 'you already have a reservation in that period',
            code: DkCode.dkk19,
            details: '{"limit": 3}',
          ),
        ),
        contains('You may hold 3 bookings'),
      );
      // What enforce_one_place raises today: no DETAIL, the count in words.
      expect(
        _words(
          refused(
            message:
                'you already have a reservation in that period '
                '(at most 2 at a time)',
            code: DkCode.dkk19,
          ),
        ),
        contains('You may hold 2 bookings'),
      );
    });

    test('another code never reads a limit out of its words', () {
      final other = refused(
        message: 'reservation limit reached — at most 2 at a time',
        code: DkCode.dkk03,
      );
      expect(other.refusal.limit, isNull);
    });
  });
}
