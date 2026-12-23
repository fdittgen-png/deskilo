// SPDX-License-Identifier: AGPL-3.0-or-later

/// Workspace booking-granularity rule (#200) — stored inside the
/// `booking_rules` jsonb under [BookingRulesKeys.granularity] and
/// enforced server-side by `enforce_booking_rules` (migration 0025).
///
/// Under [halfDay] a booking must cover exactly one of the canonical
/// workspace-local windows — 00:00–13:00 (morning), 13:00–24:00
/// (afternoon) or 00:00–24:00 (full day) — matching the billing halves
/// (13:00 pivot, spec §7). An absent or unknown value means [flexible].
enum BookingGranularity {
  flexible('flexible'),
  halfDay('half_day'),
  minutes5('minutes_5'),
  minutes15('minutes_15'),
  minutes30('minutes_30'),
  minutes60('minutes_60'),
  fullDay('full_day'),

  /// Real hours (#446): the user books exact from→to times AND may
  /// still pick the canonical half/full-day windows — the reserve UI
  /// offers both. The server enforces no grid for it; the statement
  /// bills booked time as half-day equivalents via
  /// `WorkHours.halfDayHours`.
  hours('hours');
  // Append only (AGENT_RULES: wire values are persisted, never reorder).

  const BookingGranularity(this.wireName);

  /// Stable jsonb value inside `booking_rules` (snake_case).
  final String wireName;

  /// The UI snap of the modes that have no grid of their own (flexible,
  /// hours) and the fallback of the day-based ones: the one place this
  /// number lives (#2486). The step itself is `booking_rules.granularity`.
  static const int defaultStepMinutes = 15;

  /// Whether places are booked by real hours, and a day's use is their sum.
  bool get isByTheHour => this == hours;

  /// The step the window chips snap to: the grid's own, else the UI default.
  int get snapStepMinutes => stepMinutes ?? defaultStepMinutes;

  /// A real minute grid the server enforces (`minutes_5` .. `minutes_60`):
  /// only these widen the check-in leeway to one grid step.
  bool get isMinuteGrid =>
      this == minutes5 || this == minutes15 || this == minutes30 || this == minutes60;

  /// The time-picker snap step for minute granularities. Legacy
  /// [flexible] keeps the historical 15-minute UI snap (#184) — the
  /// server enforces nothing for it. Null for the day-based modes.
  int? get stepMinutes => switch (this) {
        minutes5 => 5,
        flexible || minutes15 || hours => defaultStepMinutes,
        minutes30 => 30,
        minutes60 => 60,
        halfDay || fullDay => null,
      };

  /// Floors [minutesOfDay] onto this granularity's grid — the ONE
  /// snapping rule every booking surface shares (#638: the booking sheet,
  /// the window edit and the extend/shrink flows each carried their own
  /// copy, and they had already drifted between flooring and rounding).
  /// Day-based modes have no grid; they keep the legacy 15-minute UI snap
  /// so a caller that reaches here with one still lands on a sane time.
  int snapMinutesOfDay(int minutesOfDay) {
    final step = stepMinutes ?? defaultStepMinutes;
    return (minutesOfDay ~/ step) * step;
  }

  /// Whole-window modes: bookings cover canonical day windows (morning /
  /// afternoon / full day for [halfDay]; the full day only for
  /// [fullDay]) instead of free from→to times.
  bool get isDayBased => this == halfDay || this == fullDay;

  /// Whether the reserve UI offers the half/full-day window chips: the
  /// day-based modes (only those) and [hours], which offers the chips
  /// NEXT TO free from→to times (#446).
  bool get offersDayWindows => isDayBased || this == hours;

  /// Whether the window chips include Morning and Afternoon beside Full day:
  /// every mode that offers day windows except [fullDay], which books whole
  /// days only (0032).
  bool get offersHalfDayChips => offersDayWindows && this != fullDay;

  /// Whether the reserve UI offers free from→to clock times: every mode
  /// that does not book whole day windows.
  bool get offersClockRange => !isDayBased;

  /// The granularity a resource with its own slot (#2631, `seats.slot_minutes`)
  /// is booked under: null keeps the [workspace] value (every existing
  /// resource); 5/15/30/60 is that minute grid; 1440 the full working day.
  /// Mirrors the server's `enforce_booking_rules(…, p_seat_id)`; any other
  /// value falls back to the workspace's, like an unknown wire value.
  static BookingGranularity forSlot(
          int? slotMinutes, BookingGranularity workspace) =>
      switch (slotMinutes) {
        5 => minutes5,
        15 => minutes15,
        30 => minutes30,
        60 => minutes60,
        1440 => fullDay,
        _ => workspace,
      };

  /// #4501 -- the slots a resource can be booked in, read from this contract: every minute grid the server enforces, then the full
  /// working day. The resource editor offers exactly these (and the database accepts exactly these: 0441).
  static List<int> get ownSlotMinutes => [
    for (final g in values)
      if (g.isMinuteGrid) g.stepMinutes!,
    1440,
  ];

  /// The granularity for [wireName]; null / unknown values fall back to
  /// [flexible] (forward compatibility: rules written by a newer app
  /// version must not crash an older client).
  static BookingGranularity fromWire(String? wireName) {
    for (final granularity in values) {
      if (granularity.wireName == wireName) return granularity;
    }
    return flexible;
  }
}

/// Keys inside the `booking_rules` jsonb touched by the client. Pinned
/// by test — renaming is a data-compatibility decision.
abstract final class BookingRulesKeys {
  static const String granularity = 'granularity';
}
