// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A booking still to come moves to another seat in one step: the same
// booking, its id and times kept, nothing cancelled and nothing booked again.
// The Demo answers as `move_reservation` does, so the refusals a member meets
// in the Demo are the server's codes and words: a seat another booking holds
// (DKK26), a booking that has started (DKK43) and one no longer reserved
// (DKK33). A refused move leaves the booking where it was.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/reservations/application/change_reservation.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/domain/reservation_refusal.dart';
import 'package:deskilo/features/reservations/presentation/booking_error_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/fake_reservation_repository.dart';
import '../../../helpers/test_clock.dart';

final _en = AppLocalizationsEn();

/// Tomorrow at [hour], business-local in the fake's world.
DateTime _tomorrow(int hour) =>
    DateTime(kTestNow.year, kTestNow.month, kTestNow.day + 1, hour);

Reservation _booking({
  required String id,
  String seatId = 'seat-4',
  String memberId = 'member-1',
  DateTime? startsAt,
  ReservationStatus status = ReservationStatus.reserved,
}) {
  final start = startsAt ?? _tomorrow(9);
  return Reservation(
    id: id,
    workspaceId: 'ws-1',
    seatId: seatId,
    memberId: memberId,
    startsAt: start,
    endsAt: start.add(const Duration(hours: 3)),
    status: status,
  );
}

/// The refusal [move] raised: its code.
Future<String?> _refusalCode(Future<Object?> move) async {
  try {
    await move;
  } on ReservationRefused catch (e) {
    return e.refusal.code;
  }
  return null;
}

void main() {
  late FakeReservationRepository repo;

  setUp(() => repo = FakeReservationRepository());

  test('a booking still to come moves to a free seat: the same booking, '
      'its times kept', () async {
    final mine = _booking(id: 'res-mine');
    repo.reservations.add(mine);

    final outcome = await moveReservationToSeat(repo, mine, seatId: 'seat-7');

    expect(outcome.reservationId, 'res-mine');
    final moved = repo.reservations.single;
    expect(
      (moved.id, moved.seatId, moved.startsAt, moved.endsAt, moved.status),
      (
        'res-mine',
        'seat-7',
        mine.startsAt,
        mine.endsAt,
        ReservationStatus.reserved,
      ),
    );
  });

  test('a seat another booking holds then is refused with DKK26, and the '
      'booking stays where it was', () async {
    final mine = _booking(id: 'res-mine');
    repo.reservations
      ..add(mine)
      ..add(_booking(id: 'res-other', seatId: 'seat-7', memberId: 'member-2'));

    final code = await _refusalCode(
      moveReservationToSeat(repo, mine, seatId: 'seat-7'),
    );

    expect(code, DkCode.dkk26);
    expect(repo.reservations.first.seatId, 'seat-4');
  });

  test('a booking that has started keeps its place (DKK43), checked in '
      'or not', () async {
    final started = _booking(
      id: 'res-started',
      startsAt: kTestNow.subtract(const Duration(hours: 1)),
    );
    final checkedIn = _booking(
      id: 'res-in',
      seatId: 'seat-5',
      startsAt: _tomorrow(14),
      status: ReservationStatus.checkedIn,
    );
    repo.reservations
      ..add(started)
      ..add(checkedIn);

    expect(
      await _refusalCode(
        moveReservationToSeat(repo, started, seatId: 'seat-7'),
      ),
      DkCode.dkk43,
    );
    expect(
      await _refusalCode(
        moveReservationToSeat(repo, checkedIn, seatId: 'seat-7'),
      ),
      DkCode.dkk43,
    );
    expect(repo.reservations.map((r) => r.seatId), ['seat-4', 'seat-5']);
  });

  test('a cancelled booking is not moved (DKK33)', () async {
    final cancelled = _booking(
      id: 'res-cancelled',
      status: ReservationStatus.cancelled,
    );
    repo.reservations.add(cancelled);

    expect(
      await _refusalCode(
        moveReservationToSeat(repo, cancelled, seatId: 'seat-7'),
      ),
      DkCode.dkk33,
    );
  });

  test('the refusals only a move meets are said in words', () {
    String words(String code) => bookingErrorText(
      _en,
      ReservationRefused(ReservationRefusal.coded(code)),
      'fallback',
    );

    expect(words(DkCode.dkk43), _en.bookingStartedKeepsPlace);
    expect(words(DkCode.dkk44), _en.bookingAwaitingDecisionKeepsPlace);
    expect(words(DkCode.dkk45), _en.bookingSpaceNeedsApprovalNotMoved);
  });
}
