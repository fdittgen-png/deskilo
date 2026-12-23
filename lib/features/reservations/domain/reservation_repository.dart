// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/data/unreadable_rows.dart';
import 'booking_intent.dart';
import 'reservation.dart';

export 'booking_intent.dart' show RequestOutcome, RequestOutcomeStatus;

/// Recurrence patterns supported by the backend (spec §5.2 subset).
enum SeriesPattern { daily, weekdays, weekly }

/// Outcome of a series creation: which instances were booked and which
/// were skipped because of conflicts (spec §5.2: never silently partial).
class SeriesResult {
  const SeriesResult({
    required this.seriesId,
    required this.booked,
    required this.skipped,
  });

  final String seriesId;
  final List<DateTime> booked;
  final List<DateTime> skipped;
}

/// Pure-Dart reservation boundary. All writes go through backend RPCs that
/// re-check conflicts transactionally — the client never decides
/// availability on its own (spec §4.2).
/// Who a kiosk badge resolved to (#616): the display name plus what the
/// receipt needs to show their profile photo (0038 avatars bucket).
typedef KioskIdentity = ({String name, String userId, bool hasAvatar});

/// What the server answers to an act at the tablet: the booking it acted on, and whether that booking waits for a decision
/// of the business ([pending]; a server that sends no such field has booked at once).
typedef KioskAnswer = ({String reservationId, bool pending});

/// #3884 -- the reservation exists, but a value of it (its status) is one
/// this version of the app does not know, so it cannot be shown.
class ReservationUnreadable implements Exception {
  const ReservationUnreadable(this.reservationId);

  final String reservationId;

  @override
  String toString() => 'ReservationUnreadable($reservationId)';
}

/// For a repository that cannot meet a value it does not know (the
/// in-memory one): its reads leave nothing out.
mixin ReadsLeaveNothingOut {
  Future<List<Reservation>> fetchWindow(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  });

  Future<List<Reservation>> fetchAllForExport(String workspaceId);

  Future<ReadWithUnreadable<List<Reservation>>> fetchWindowRead(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) async => (
    rows: await fetchWindow(workspaceId, from: from, to: to),
    unreadable: 0,
  );

  Future<ReadWithUnreadable<List<Reservation>>> fetchAllForExportRead(
    String workspaceId,
  ) async => (rows: await fetchAllForExport(workspaceId), unreadable: 0);
}

abstract class ReservationRepository {
  /// Active + recent reservations of the workspace intersecting
  /// [from, to). Includes all statuses so history views work.
  Future<List<Reservation>> fetchWindow(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  });

  /// [fetchWindow] and how many reservations the window holds that this
  /// build could not read (#3884: a status it does not know). A caller that
  /// writes a file or decides availability reads the count too.
  Future<ReadWithUnreadable<List<Reservation>>> fetchWindowRead(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  });

  /// [fetchAllForExport] and how many reservations could not be read.
  Future<ReadWithUnreadable<List<Reservation>>> fetchAllForExportRead(
    String workspaceId,
  );

  /// EVERY reservation of the workspace, oldest first — the reservations
  /// and check-ins tabs of the data export (#395). Not windowed: an
  /// export that silently clips history reads as complete when it is not.
  Future<List<Reservation>> fetchAllForExport(String workspaceId);

  /// One reservation by id, or null when it no longer exists — message
  /// references (#523) resolve live and must survive deletions. Throws
  /// [ReservationUnreadable] when it exists but this build cannot read it
  /// (#3884): that is not "gone".
  Future<Reservation?> fetchById(String reservationId);

  /// Creates a reservation for the signed-in member. [checkIn] makes it an
  /// atomic walk-up (reservation + check-in in one transaction).
  ///
  /// [requestId] is the client request id the server claims before it
  /// books (#1241). Null mints a fresh one; #1855 passes the ORIGINAL id
  /// of an interrupted booking, so a recovery is a replay of that request
  /// and never a second one.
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
  });

  /// #1855 — what became of MY request [requestId] in [workspaceId]:
  /// committed (with the reservation), still in progress, or absent. The
  /// server answers for the caller's own requests only.
  Future<RequestOutcome> requestOutcome(String workspaceId, String requestId);

  /// Admin/owner books FOR another member (#106): tentative reservation
  /// that blocks the seat + pending event the subject must accept.
  /// Returns the pending event id.
  Future<String> createFor({
    required String workspaceId,
    required String subjectMemberId,
    String? seatId,
    String? levelId,
    required DateTime startsAt,
    required DateTime endsAt,
  });

  Future<void> checkIn(String reservationId);
  Future<void> checkOut(String reservationId);
  Future<void> cancel(String reservationId);

  /// Kiosk elevation (RPC `kiosk_act`, migration 0043): the signed-in
  /// KIOSK account performs [action] AS the member the badge [badgeToken]
  /// resolves to — 'reserve' | 'check_in' | 'check_out'. Stateless: the
  /// member's "session" begins and ends inside the call, so nothing is
  /// cached on the device.
  /// Kiosk identification (RPC `kiosk_identify`, 0054 → 0117): who
  /// does [badgeToken] belong to? Resolves the badge to the member's
  /// display name WITHOUT acting — the confirm step between reading the
  /// badge and running [kioskAct]. Pinned refusal: 'badge not
  /// recognized'.
  Future<KioskIdentity> kioskIdentify({
    required String workspaceId,
    required String badgeToken,
  });

  /// Performs [action] as the member of the badge and answers with the booking it acted on.
  Future<KioskAnswer> kioskAct({
    required String workspaceId,
    required String badgeToken,
    required String action,
    String? seatId,
    String? levelId,
    DateTime? startsAt,
    DateTime? endsAt,
  });

  /// Atomically moves MY still-'reserved' booking to a new window on the
  /// same seat (update_reservation, 0033) — rules, closures, seat blocks
  /// and quota re-checked server-side.
  Future<void> updateTimes(
    String reservationId, {
    required DateTime startsAt,
    required DateTime endsAt,
  });

  /// Moves MY booking still to come to the seat [seatId] in one step
  /// (`move_reservation`) and, when given, to the new window
  /// [startsAt]–[endsAt] (else the booking keeps its times). The server also
  /// moves onto a whole desk, office or level; the app's plan picker offers
  /// seats, so this asks for a seat. The booking keeps its id, so nothing is
  /// cancelled and the place cannot be lost between two writes. Refuses with a
  /// `ReservationRefused` a place taken or blocked in the window, a booking
  /// that has started (DKK43) or one a decision is pending on (DKK44).
  Future<void> movePlace(
    String reservationId, {
    required String seatId,
    DateTime? startsAt,
    DateTime? endsAt,
  });

  /// Books a recurring series; the backend expands instances and reports
  /// conflicts as skipped.
  /// Exactly one of [seatId], [deskId], [officeId], [levelId] (0065):
  /// whole-space series carry the same repetition as seats.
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
  });

  /// Turns MY single booking into a repeat, in ONE transaction
  /// (`convert_to_series`, 0224 — #1394).
  ///
  /// The client used to do this as `cancel` then `createSeries`. Each is
  /// transactional alone; the composition was not. And the failure is
  /// the ordinary path rather than a race: `create_series` reports a
  /// date it cannot book as SKIPPED rather than raising, so when no date
  /// is available it returns normally with an empty `booked` — leaving
  /// the member with the original already cancelled and nothing in its
  /// place, and no error to show them.
  ///
  /// So this throws when the repeat books nothing, and the cancel rolls
  /// back with it. A partial result still comes back whole: skipping
  /// some dates is a real outcome the caller reports, losing the
  /// original is not.
  ///
  /// [start] and [end] are the window the member asked for, which is not
  /// necessarily the one that is stored: the detail sheet collects a new
  /// window and a pattern in the same gesture (#1562). The repeat — and
  /// every conflict, closure and quota check it runs per date — is built
  /// from THIS window. Pass the reservation's own start and end to
  /// convert without moving it.
  Future<SeriesResult> convertToSeries(
    String reservationId, {
    required DateTime start,
    required DateTime end,
    required SeriesPattern pattern,
    required DateTime until,
  });

  /// Cancels a whole series, or only instances starting at/after [from].
  Future<int> cancelSeries(String seriesId, {DateTime? from});
}
