// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4842 — booking a past day from the calendar answered "the seat may have
// just been taken": the Demo's booking contract threw an uncoded error for a
// past day, so every screen fell back to its "taken" sentence, and a booking
// made for someone else skipped the contract altogether. Both now answer as
// the server does (DKK11), and the words say the period is over.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/reservations/presentation/booking_error_text.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/mock_providers.dart';

/// The day before the fake's today ([kTestNow], 13 May), 10:00 to 14:00.
final DateTime _from = DateTime(2026, 5, 12, 10);
final DateTime _to = DateTime(2026, 5, 12, 14);

Matcher _saysPast() => throwsA(
  isA<ReservationRefused>()
      .having((e) => e.refusal.code, 'code', DkCode.dkk11)
      .having(
        (e) => bookingErrorText(
          englishL10n,
          e,
          englishL10n.reserveBookingFailed,
        ),
        'words',
        englishL10n.bookingPastError,
      ),
);

void main() {
  test('a past day booked for oneself says it is in the past', () async {
    final repo = FakeReservationRepository();
    await expectLater(
      repo.create(
        workspaceId: 'ws-1',
        seatId: 'seat-1',
        startsAt: _from,
        endsAt: _to,
      ),
      _saysPast(),
    );
    expect(repo.reservations, isEmpty);
  });

  test('a past day booked for someone else says it is in the past', () async {
    final repo = FakeReservationRepository();
    await expectLater(
      repo.createFor(
        workspaceId: 'ws-1',
        subjectMemberId: 'member-2',
        seatId: 'seat-1',
        startsAt: _from,
        endsAt: _to,
      ),
      _saysPast(),
    );
    expect(repo.reservations, isEmpty);
  });

  test('the past answer is never the "taken" sentence', () async {
    final repo = FakeReservationRepository();
    Object? error;
    try {
      await repo.create(
        workspaceId: 'ws-1',
        seatId: 'seat-1',
        startsAt: _from,
        endsAt: _to,
      );
    } on Object catch (e) {
      error = e;
    }
    expect(
      bookingErrorText(englishL10n, error!, englishL10n.reserveBookingFailed),
      isNot(englishL10n.reserveBookingFailed),
    );
  });

  test('earlier today stays bookable, like the server', () async {
    final repo = FakeReservationRepository();
    await repo.create(
      workspaceId: 'ws-1',
      seatId: 'seat-1',
      startsAt: kTestNow.subtract(const Duration(hours: 2)),
      endsAt: kTestNow.subtract(const Duration(hours: 1)),
    );
    expect(repo.reservations, hasLength(1));
  });
}
