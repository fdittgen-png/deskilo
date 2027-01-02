// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/settings/setting_defaults.g.dart';
import '../../../core/time/workspace_time.dart';
import '../../workspace/domain/booking_granularity.dart';

part 'reservation.freezed.dart';

/// Lifecycle per spec §3. Persisted by name — never rename values.
enum ReservationStatus { reserved, checkedIn, completed, cancelled, released }

/// Maps the snake_case DB status strings (checked_in) to the enum; null for
/// a status this build does not know (#3884): the reader leaves that row
/// out and says so, it never reads it as a status it is not.
ReservationStatus? reservationStatusFromDb(String? value) => switch (value) {
      'reserved' => ReservationStatus.reserved,
      'checked_in' => ReservationStatus.checkedIn,
      'completed' => ReservationStatus.completed,
      'cancelled' => ReservationStatus.cancelled,
      'released' => ReservationStatus.released,
      _ => null,
    };

/// #3884 -- the area under which the workspace's unreadable reservations are
/// counted (per workspace: a read for another one replaces them) and every
/// screen that draws bookings says so.
const String reservationsArea = 'reservations';

String reservationStatusToDb(ReservationStatus status) => switch (status) {
      ReservationStatus.reserved => 'reserved',
      ReservationStatus.checkedIn => 'checked_in',
      ReservationStatus.completed => 'completed',
      ReservationStatus.cancelled => 'cancelled',
      ReservationStatus.released => 'released',
    };

/// A booking of one seat — or one whole office, or one whole level
/// (spec §3, 0050).
@freezed
sealed class Reservation with _$Reservation implements SystemStamped {
  const Reservation._();

  const factory Reservation({
    required String id,
    required String workspaceId,
    String? seatId,
    String? deskId,
    String? officeId,

    /// Set when the booking covers a WHOLE level (0050); exactly one of
    /// seat/office/level is non-null.
    String? levelId,
    required String memberId,
    required DateTime startsAt,
    required DateTime endsAt,
    required ReservationStatus status,
    String? seriesId,

    /// Repetition modality of the series ('daily' / 'weekdays' /
    /// 'weekly', 0034); null on single bookings and pre-0034 series.
    String? seriesPattern,
    DateTime? checkedInAt,
    DateTime? checkedOutAt,

    /// Audit substitution snapshot (#587): the human-readable chain
    /// (workspace · level · room · table · chair, up to the deleted
    /// target's depth) written when an OWNER deleted the plan object
    /// this reservation pointed at. Null while the target lives.
    String? spaceLabel,

    /// Rented out to a customer at the rental price, rather than booked by a member.
    @Default(false) bool rented,
    /// #992 — the server's stamp on this row.
    @Default(SystemColumns.none) SystemColumns system,
  }) = _Reservation;

  /// How early check-in opens before the start (spec §4.3, #408): the
  /// registry's default of `booking.check_in_leeway_minutes` (#2486); a
  /// workspace's own value is passed as `leeway` to the methods below.
  static const checkInLeeway = Duration(minutes: SettingDefaults.bookingCheckInLeewayMinutes);

  /// The allowance on [granularity]'s grid: the setting, widened to one
  /// grid step when that is longer (`greatest(setting, step)`, the server's
  /// rule in `check_in_reservation`).
  static Duration _allowance(Duration leeway, BookingGranularity? granularity) {
    final step = granularity != null && granularity.isMinuteGrid ? granularity.stepMinutes : null;
    return step != null && step > leeway.inMinutes ? Duration(minutes: step) : leeway;
  }

  /// The display name of the booked space: the live plan name while the
  /// target exists, else the #587 substitution snapshot written when the
  /// plan object was deleted — past bookings stay traceable.
  String spaceNameFrom(Map<String, String> targetNames) =>
      targetNames[seatId ?? deskId ?? officeId ?? levelId] ??
      spaceLabel ??
      '';

  bool get isActive =>
      status == ReservationStatus.reserved ||
      status == ReservationStatus.checkedIn;

  /// Presence rule (#408 → 0113/#600): checking in means "I am here".
  /// Base window is `[startsAt − 15 min, endsAt)`; minute grids widen
  /// the leeway to one grid step, and under the day-based and hours
  /// granularities the slot IS the working day, so ANY arrival on the
  /// slot's workspace-local day counts (an early same-day check-in the
  /// old flat leeway silently hid from the UI). Mirrors
  /// `check_in_reservation` (0113); the server stays the authority.
  bool checkInWindowOpen(
    DateTime now, {
    BookingGranularity? granularity,
    Duration leeway = checkInLeeway,
  }) {
    if (status != ReservationStatus.reserved || !now.isBefore(endsAt)) {
      return false;
    }
    if (!now.isBefore(startsAt.subtract(_allowance(leeway, granularity)))) return true;
    return granularity != null &&
        (granularity.isDayBased || granularity == BookingGranularity.hours) &&
        WorkspaceTime.dateOf(startsAt) == WorkspaceTime.dateOf(now);
  }

  /// The instant the check-in window OPENS — derived from the very rule
  /// [checkInWindowOpen] gates on (#636). The disabled tile used to
  /// announce `start − 15 min` while the gate had already widened the
  /// leeway to the grid step (or opened for the whole day), so it named
  /// a time the gate did not use — worse than saying nothing.
  DateTime checkInOpensAt({BookingGranularity? granularity, Duration leeway = checkInLeeway}) {
    if (granularity != null &&
        (granularity.isDayBased || granularity == BookingGranularity.hours)) {
      // The slot IS the working day: the window opens with that day.
      final day = WorkspaceTime.dateOf(startsAt);
      return WorkspaceTime.at(day.year, day.month, day.day);
    }
    return startsAt.subtract(_allowance(leeway, granularity));
  }

  /// Active and covering the instant [at] (start inclusive, end exclusive).
  bool coversInstant(DateTime at) =>
      isActive && !at.isBefore(startsAt) && at.isBefore(endsAt);

  /// Active and overlapping the half-open window `[from, to)` (#184): a
  /// reservation ending exactly at [from] or starting exactly at [to] does
  /// NOT overlap — mirroring [coversInstant]'s end-exclusive semantics.
  bool coversRange(DateTime from, DateTime to) =>
      isActive && from.isBefore(endsAt) && startsAt.isBefore(to);

  /// Whether this booking HOLDS (or held) its space at all: an active
  /// one, or a completed one — that a stay happened is part of the day.
  bool get held => isActive || status == ReservationStatus.completed;

  /// Until when it holds the space: the check-out for a completed stay
  /// (an early check-out freed the rest of the window), the end otherwise.
  DateTime get heldUntil => status == ReservationStatus.completed
      ? (checkedOutAt ?? endsAt)
      : endsAt;

  /// What the plan, the timeline and the grids DRAW: like [coversRange],
  /// and a completed stay keeps its place for the time it was held. A
  /// window booked after it ended today is completed by the server's
  /// day-end sweep on the very next read (0075), and used to vanish
  /// right after its success message. Decisions about a new booking
  /// stay on [coversRange] and the server.
  ///
  /// With [now], a window that is running ends for a completed stay at the
  /// moment of leaving: the person is gone and the place is free, while the
  /// same stay goes on being shown in a window that is over.
  bool holdsRange(DateTime from, DateTime to, {DateTime? now}) =>
      held &&
      !(now != null &&
          status == ReservationStatus.completed &&
          !now.isBefore(from) &&
          now.isBefore(to) &&
          !heldUntil.isAfter(now)) &&
      startsAt.isBefore(heldUntil) &&
      from.isBefore(heldUntil) &&
      startsAt.isBefore(to);
}
