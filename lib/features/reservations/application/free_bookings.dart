// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The coming bookings of somebody who has left, and freeing them: each is cancelled by the server's own way of cancelling a
// booking, so what may not be cancelled stays and is counted.
import '../../../core/trace/trace_logger.dart';
import '../domain/reservation.dart';
import '../domain/reservation_repository.dart';

/// What became of the bookings that were to be freed.
typedef FreedBookings = ({int freed, int kept});

/// Reads and frees the coming bookings of one member.
class FreeBookings {
  const FreeBookings(this._reservations);

  final ReservationRepository _reservations;

  /// A booking has no last possible day, so the read has none either.
  static final DateTime _noEnd = DateTime.utc(9999);

  /// The bookings of [memberId] that begin after [now] and still hold their place, the earliest first.
  Future<List<Reservation>> comingOf(String workspaceId, String memberId, DateTime now) async {
    final day = now.toUtc();
    final window = await _reservations.fetchWindow(
      workspaceId,
      from: DateTime.utc(day.year, day.month, day.day),
      to: _noEnd,
    );
    return [
      for (final r in window)
        if (r.memberId == memberId && r.status == ReservationStatus.reserved && r.startsAt.isAfter(now)) r,
    ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  /// Cancels each of [bookings]; one that is refused does not keep the others from being freed.
  Future<FreedBookings> free(List<Reservation> bookings) async {
    var freed = 0;
    for (final booking in bookings) {
      try {
        await _reservations.cancel(booking.id);
        freed++;
      } on Object catch (e, st) {
        TraceLogger.instance.warn('reservations', 'a booking of who left could not be freed', error: e, stackTrace: st);
      }
    }
    return (freed: freed, kept: bookings.length - freed);
  }
}
