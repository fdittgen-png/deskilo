// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's reservations: an in-memory [ReservationRepository] mimicking the DB exclusion constraint and the RPC state
// checks (fakes over mocks).
//
// #4718 -- the facade over small units under reservations/: the pure booking rules (demo_reservation_rules.dart), the
// book a test sets up (demo_reservation_book.dart, which this class extends), and one class per concern: the reads
// (demo_reservation_reads.dart), the creation pipeline (demo_reservation_create.dart), the presence
// (demo_reservation_presence.dart), the wall device (demo_reservation_kiosk.dart) and the repeats
// (demo_reservation_series.dart). The features' domain comes in through one door (demo_reservations_domain.dart).
import 'reservations/demo_reservation_book.dart';
import 'reservations/demo_reservation_create.dart';
import 'reservations/demo_reservation_kiosk.dart';
import 'reservations/demo_reservation_presence.dart';
import 'reservations/demo_reservation_reads.dart';
import 'reservations/demo_reservation_series.dart';
import 'reservations/demo_reservations_domain.dart';

class FakeReservationRepository extends DemoReservationBook with ReadsLeaveNothingOut implements ReservationRepository {
  FakeReservationRepository({super.myMemberId, super.actor});

  late final _reads = DemoReservationReads(this);
  late final _create = DemoReservationCreate(this);
  late final _presence = DemoReservationPresence(this);
  late final _kiosk = DemoReservationKiosk(this);
  late final _series = DemoReservationSeries(this, this);

  /// Called with the id of a booking once it was cancelled: its waiting request ends with it.
  void Function(String reservationId)? onCancelled;

  /// Asked before a booking gets another time or place: throws when something outside the bookings forbids it, as a
  /// rental that is on an invoice.
  void Function(String reservationId)? refuseMove;

  /// Asked before a booking is cancelled, alone or in a series: throws when the person may not end it, as a rental of
  /// theirs that the business alone ends.
  void Function(Reservation booking)? refuseCancel;

  /// Asked before a booking gets another place or the times [startsAt] to [endsAt]: throws when a decision about it forbids
  /// that, one that waits or one that more time would need.
  void Function(Reservation booking, {DateTime? startsAt, DateTime? endsAt})? refuseUndecided;

  /// Asks both before a change of the booking [reservationId].
  void _askChange(String reservationId, {DateTime? startsAt, DateTime? endsAt}) {
    refuseMove?.call(reservationId);
    final booking = reservations.where((r) => r.id == reservationId).firstOrNull;
    if (booking != null) refuseUndecided?.call(booking, startsAt: startsAt, endsAt: endsAt);
  }

  // ── the reads (reservations/demo_reservation_reads.dart) ──

  @override
  Future<Reservation?> fetchById(String reservationId) async => _reads.byId(reservationId);

  @override
  Future<List<Reservation>> fetchAllForExport(String workspaceId) async => _reads.allForExport(workspaceId);

  @override
  Future<List<Reservation>> fetchWindow(String workspaceId, {required DateTime from, required DateTime to}) async =>
      _reads.window(workspaceId, from: from, to: to);

  @override
  Future<RequestOutcome> requestOutcome(String workspaceId, String requestId) async =>
      _reads.outcome(workspaceId, requestId);

  // ── the creation (reservations/demo_reservation_create.dart) ──

  @override
  Future<String> create({
    required String workspaceId,
    String? seatId,
    String? deskId,
    String? officeId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
    bool checkIn = false,
    String? requestId,
  }) async => _create.create((
    workspaceId: workspaceId,
    seatId: seatId,
    deskId: deskId,
    officeId: officeId,
    levelId: levelId,
    startsAt: startsAt,
    endsAt: endsAt,
    checkIn: checkIn,
    requestId: requestId,
  ));

  @override
  Future<String> createFor({
    required String workspaceId,
    required String subjectMemberId,
    String? seatId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
  }) async => _create.createFor(
    workspaceId,
    subjectMemberId,
    seatId: seatId,
    levelId: levelId,
    startsAt: startsAt,
    endsAt: endsAt,
  );

  // ── the presence (reservations/demo_reservation_presence.dart) ──

  @override
  Future<void> checkIn(String reservationId) async => _presence.checkIn(reservationId);

  @override
  Future<void> checkOut(String reservationId) async => _presence.checkOut(reservationId);

  @override
  Future<void> cancel(String reservationId) async {
    if (reservations.where((r) => r.id == reservationId).firstOrNull case final booking?) refuseCancel?.call(booking);
    _presence.cancel(reservationId);
    onCancelled?.call(reservationId);
  }

  @override
  Future<void> updateTimes(String reservationId, {required DateTime startsAt, required DateTime endsAt}) async {
    _askChange(reservationId, startsAt: startsAt, endsAt: endsAt);
    _presence.updateTimes(reservationId, startsAt, endsAt);
  }

  @override
  Future<void> movePlace(
    String reservationId, {
    required String seatId,
    DateTime? startsAt,
    DateTime? endsAt,
  }) async {
    _askChange(reservationId);
    _presence.movePlace(reservationId, seatId: seatId, startsAt: startsAt, endsAt: endsAt);
  }

  // ── the wall device (reservations/demo_reservation_kiosk.dart) ──

  @override
  Future<KioskIdentity> kioskIdentify({required String workspaceId, required String badgeToken}) async =>
      _kiosk.identify(badgeToken);

  @override
  Future<KioskAnswer> kioskAct({
    required String workspaceId,
    required String badgeToken,
    required String action,
    String? seatId,
    String? levelId,
    DateTime? startsAt,
    DateTime? endsAt,
  }) async => _kiosk.act((
    workspaceId: workspaceId,
    badgeToken: badgeToken,
    action: action,
    seatId: seatId,
    levelId: levelId,
    startsAt: startsAt,
    endsAt: endsAt,
  ));

  // ── the repeats (reservations/demo_reservation_series.dart) ──

  @override
  Future<SeriesResult> createSeries({
    required String workspaceId,
    String? seatId,
    String? deskId,
    String? officeId,
    String? levelId,
    required DateTime firstStart,
    required DateTime firstEnd,
    required SeriesPattern pattern,
    required DateTime until,
  }) async => _series.create((
    workspaceId: workspaceId,
    seatId: seatId,
    deskId: deskId,
    officeId: officeId,
    levelId: levelId,
    firstStart: firstStart,
    firstEnd: firstEnd,
    pattern: pattern,
    until: until,
  ));

  @override
  Future<SeriesResult> convertToSeries(
    String reservationId, {
    required DateTime start,
    required DateTime end,
    required SeriesPattern pattern,
    required DateTime until,
  }) {
    refuseMove?.call(reservationId);
    return _series.convert(reservationId, start: start, end: end, pattern: pattern, until: until);
  }

  @override
  Future<int> cancelSeries(String seriesId, {DateTime? from}) async {
    if (reservations.where((r) => r.seriesId == seriesId).firstOrNull case final booking?) refuseCancel?.call(booking);
    return _series.cancel(seriesId, from: from);
  }
}
