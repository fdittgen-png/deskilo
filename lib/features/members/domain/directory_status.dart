// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Pure status derivation for the member directory. Since #237 a member
// row carries TWO independent indicators instead of one merged status
// (#224/#222): a presence chip (online > relative last-seen) and a
// reservation chip (checked in now > reserved now > next upcoming
// reservation within [DirectoryReservationRules.upcomingWindow]).
import '../../../core/presence/presence_rules.dart';
import '../../../core/settings/setting_defaults.g.dart';
import '../../reservations/domain/reservation.dart';

/// Reservation-chip tuning (#237), pinned by test (no magic numbers rule).
abstract final class DirectoryReservationRules {
  /// How far ahead the directory looks for a member's next reservation.
  /// A booking starting exactly `now + upcomingWindow` still shows; the
  /// 15th day does not.
  static const Duration upcomingWindow =
      Duration(days: SettingDefaults.directoryUpcomingWindowDays);
}

/// The two presence states of the directory presence chip.
enum DirectoryPresenceKind { online, offline }

/// Resolved presence of one member — the left indicator of a row (#237).
class DirectoryPresence {
  const DirectoryPresence._(this.kind, {this.lastSeenAt});

  final DirectoryPresenceKind kind;

  /// Last heartbeat for [DirectoryPresenceKind.offline]; null when the
  /// member was never seen (renders no presence chip at all).
  final DateTime? lastSeenAt;
}

/// Resolves the presence indicator of a member from its profile
/// heartbeat: **online** when the heartbeat is younger than
/// [PresenceRules.onlineWindow] ([resolvePresence], #223), otherwise
/// **offline** carrying `lastSeenAt` for the relative label (null =
/// never seen, no chip).
///
/// [isSelf] short-circuits to online: the signed-in member is reading
/// this very screen, so their own presence is a fact, not a fetched
/// timestamp. Their stored heartbeat is at most a few minutes old but the
/// snapshot the directory holds can be much older, which used to show
/// people "20 min" away from themselves.
DirectoryPresence resolveDirectoryPresence({
  required DateTime? lastSeenAt,
  required DateTime now,
  bool isSelf = false,
  Duration onlineWindow = PresenceRules.onlineWindow,
}) {
  if (isSelf ||
      resolvePresence(lastSeenAt: lastSeenAt, now: now, onlineWindow: onlineWindow) ==
          PresenceStatus.online) {
    return const DirectoryPresence._(DirectoryPresenceKind.online);
  }
  return DirectoryPresence._(DirectoryPresenceKind.offline,
      lastSeenAt: lastSeenAt);
}

/// Resolved reservation indicator of one member — the right indicator of
/// a row (#237). Exactly one of the three concrete states, or null when
/// the member has no relevant booking (no reservation chip).
sealed class ReservationInfo {
  const ReservationInfo(this.reservation);

  /// The reservation backing the chip; the UI resolves the seat/office
  /// name via `targetNames[reservation.seatId ?? reservation.officeId]`.
  final Reservation reservation;
}

/// A checked-in reservation covers now — the member is physically in.
final class CheckedInNow extends ReservationInfo {
  const CheckedInNow(super.reservation);
}

/// An active reservation covers now but was not checked in (yet).
final class ReservedNow extends ReservationInfo {
  const ReservedNow(super.reservation);
}

/// The member's NEXT active reservation, starting after [DateTime] `now`
/// and within [DirectoryReservationRules.upcomingWindow].
final class UpcomingReservation extends ReservationInfo {
  const UpcomingReservation(super.reservation);
}

/// Resolves the reservation indicator of the member [memberId] from
/// [reservations] (any list covering now and the upcoming window — the
/// directory feeds the merged month windows, see
/// `directoryReservationsProvider`), in priority order:
///
/// - [CheckedInNow]: a reservation with [ReservationStatus.checkedIn]
///   covering [now].
/// - [ReservedNow]: an active reservation covering [now] without
///   check-in.
/// - [UpcomingReservation]: the earliest still-active reservation with
///   `startsAt` in `(now, now + upcomingWindow]` — start exactly on the
///   window edge included, anything later excluded.
/// - null: nothing relevant. Cancelled/released/completed bookings never
///   surface ([Reservation.isActive]).
ReservationInfo? resolveReservationInfo({
  required String memberId,
  required List<Reservation> reservations,
  required DateTime now,
  Duration upcomingWindow = DirectoryReservationRules.upcomingWindow,
}) {
  final mine = reservations.where((r) => r.memberId == memberId);

  Reservation? reservedNow;
  Reservation? upcoming;
  final horizon = now.add(upcomingWindow);

  for (final r in mine) {
    if (r.coversInstant(now)) {
      if (r.status == ReservationStatus.checkedIn) return CheckedInNow(r);
      reservedNow ??= r;
      continue;
    }
    if (r.isActive &&
        r.startsAt.isAfter(now) &&
        !r.startsAt.isAfter(horizon) &&
        (upcoming == null || r.startsAt.isBefore(upcoming.startsAt))) {
      upcoming = r;
    }
  }

  if (reservedNow != null) return ReservedNow(reservedNow);
  if (upcoming != null) return UpcomingReservation(upcoming);
  return null;
}

/// #1154 — the month's reservations by member, computed ONCE per build:
/// both row resolvers filter by member first, so handing each row its
/// own slice is the same answer without a members × reservations rescan.
Map<String, List<Reservation>> reservationsByMemberOf(
  List<Reservation> reservations,
) {
  final byMember = <String, List<Reservation>>{};
  for (final r in reservations) {
    (byMember[r.memberId] ??= []).add(r);
  }
  return byMember;
}

/// What the member page says of [memberId]'s bookings: the sentence about
/// now or the next one, and the list from now on. Both come from the same
/// still-active bookings, so the sentence never says "none" above a list.
({ReservationInfo? info, List<Reservation> upcoming}) memberBookingsOf(
  String memberId,
  List<Reservation> reservations,
  DateTime now,
) {
  final upcoming = upcomingReservationsFor(memberId, reservations, now);
  final info = resolveReservationInfo(
    memberId: memberId,
    reservations: upcoming,
    now: now,
  );
  return (
    // The months read reach past the directory's window: the next booking
    // is named here even when it lies beyond it.
    info: info ??
        (upcoming.isEmpty ? null : UpcomingReservation(upcoming.first)),
    upcoming: upcoming,
  );
}

/// This member's still-active bookings from [now] onward, soonest first
/// — what the detail sheet lists (#237's [directoryReservations] window,
/// i.e. up to two weeks out). A booking already running (checked in or
/// covering now) is included; cancelled/past ones are dropped.
List<Reservation> upcomingReservationsFor(
  String memberId,
  List<Reservation> reservations,
  DateTime now,
) {
  final upcoming = reservations
      .where(
        (r) =>
            r.memberId == memberId && r.isActive && r.endsAt.isAfter(now),
      )
      .toList()
    ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  return upcoming;
}
