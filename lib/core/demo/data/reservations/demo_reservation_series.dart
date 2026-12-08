// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- a repeat: a series booked date by date (a taken date lands in the skip report), a booking converted into
// one in one transaction (convert_to_series, 0224/0256), and a series cancelled from a date on.
import 'demo_reservation_book.dart';
import 'demo_reservation_rules.dart';
import 'demo_reservations_domain.dart';

/// What a series asks for: the port's createSeries, as one value.
typedef DemoSeriesAsk = ({
  String workspaceId,
  String? seatId,
  String? deskId,
  String? officeId,
  String? levelId,
  DateTime firstStart,
  DateTime firstEnd,
  SeriesPattern pattern,
  DateTime until,
});

class DemoReservationSeries {
  /// [port] is the repository itself: a conversion books through its createSeries, as a subclass may refine it.
  DemoReservationSeries(this._b, this._port);

  final DemoReservationBook _b;
  final ReservationRepository _port;

  SeriesResult create(DemoSeriesAsk ask) {
    final seriesId = _b.nextId('series');
    final booked = <DateTime>[];
    final skipped = <DateTime>[];
    for (final w in demoSeriesWindows(
      ask.firstStart,
      ask.firstEnd,
      ask.pattern,
      ask.until,
    )) {
      if (_taken(ask.seatId, w.start, w.end)) {
        skipped.add(w.start);
        continue;
      }
      _b.reservations.add(
        Reservation(
          id: _b.nextId('res'),
          workspaceId: ask.workspaceId,
          seatId: ask.seatId,
          deskId: ask.deskId,
          officeId: ask.officeId,
          levelId: ask.levelId,
          memberId: _b.myMemberId,
          startsAt: w.start,
          endsAt: w.end,
          status: ReservationStatus.reserved,
          seriesId: seriesId,
          seriesPattern: ask.pattern.name,
        ),
      );
      booked.add(w.start);
    }
    return SeriesResult(seriesId: seriesId, booked: booked, skipped: skipped);
  }

  /// A date the series skips: the seat is taken (whole-space series lean on the widget-level conflict displays; the
  /// server re-checks), or the member is busy then (0079 trigger mirror) -- both land in the skip report.
  bool _taken(String? seatId, DateTime start, DateTime end) =>
      (seatId != null && _b.overlapsActive(seatId, null, start, end)) ||
      demoMemberBusy(_b.reservations, _b.myMemberId, start, end) > 0;

  /// Mirrors convert_to_series (0224): one transaction, and a conversion that books nothing is not a conversion.
  Future<SeriesResult> convert(
    String reservationId, {
    required DateTime start,
    required DateTime end,
    required SeriesPattern pattern,
    required DateTime until,
  }) async {
    final i = _b.reservations.indexWhere((r) => r.id == reservationId);
    if (i < 0) throw StateError('not your reservation');
    final original = _b.reservations[i];
    _convertible(original);
    // The cancel happens first here too, so the series sees the seat and the member as free -- exactly as the
    // server's transaction does.
    _b.reservations[i] = original.copyWith(status: ReservationStatus.cancelled);
    // #1562 -- the repeat is built from the window the member chose, not from the one that happens to be stored.
    // `convert_to_series` (0256) takes the same pair and defaults it to the stored row.
    final result = await _port.createSeries(
      workspaceId: original.workspaceId,
      seatId: original.seatId,
      firstStart: start,
      firstEnd: end,
      pattern: pattern,
      until: until,
    );
    if (result.booked.isEmpty) {
      // The whole point: roll the cancel back with the refusal, so the member keeps what they had.
      _b.reservations.removeWhere((r) => r.seriesId == result.seriesId);
      _b.reservations[i] = original;
      throw StateError(
        'the repeat could not book any date — your booking is unchanged',
      );
    }
    return result;
  }

  void _convertible(Reservation original) {
    if (original.status != ReservationStatus.reserved) {
      throw StateError('only an upcoming reservation can become a repeat');
    }
    if (original.seatId == null) {
      throw StateError('only a seat booking can become a repeat');
    }
    if (original.seriesId != null) {
      throw StateError('this booking is already part of a repeat');
    }
  }

  int cancel(String seriesId, {DateTime? from}) {
    var count = 0;
    for (var i = 0; i < _b.reservations.length; i++) {
      final r = _b.reservations[i];
      if (r.seriesId == seriesId &&
          r.status == ReservationStatus.reserved &&
          (from == null || !r.startsAt.isBefore(from))) {
        _b.reservations[i] = r.copyWith(status: ReservationStatus.cancelled);
        count++;
      }
    }
    if (count == 0) throw StateError('nothing to cancel');
    return count;
  }
}
