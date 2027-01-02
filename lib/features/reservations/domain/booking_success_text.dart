// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';

/// THE booking-success → user-message mapper (#663), the counterpart of
/// `bookingErrorText`.
///
/// Every refusal already explains itself; a SUCCESS did not. On the plan
/// and in the Reserve hub an ordinary booking — and a walk-up check-in —
/// completed with no message at all: the seat quietly changed colour
/// once the data refreshed. On a busy floor, or a slow connection where
/// the repaint lags the write, "it worked" and "nothing happened" look
/// identical, and the member's only recourse is to try again and risk a
/// second booking.
///
/// So an attempt now ends exactly one of two ways: the booking, named
/// and dated, or the reason it was refused. Never silence.
///
/// Shared rather than pasted, for the reason `bookingErrorText` gives in
/// its own header: the same switch lived on four screens and drifted.
String bookingSuccessText(
  AppLocalizations l10n,
  AppFormat format, {
  required bool checkedIn,
  required DateTime start,
  required DateTime end,
  String? spaceName,
  DateTime? now,
}) {
  // Times, not durations: "until 12:00" is what a member checks against
  // the clock on the wall. Locale-aware — never a raw toString (a HARD
  // RULE of this project).
  //
  // Formatting must NOT be able to throw here. The confirmation is
  // raised on the success path, inside the same try/catch that reports
  // refusals — so an uninitialised locale would turn a booking that
  // WORKED into a message saying it failed, which is the exact bug this
  // whole change exists to remove. Fall back to a plain 24-hour clock
  // instead; a slightly less local-looking time beats a lie.
  final until = _hm(format, end);
  final space = (spaceName ?? '').trim();

  if (checkedIn) {
    // A check-in is happening NOW, so only the end matters.
    if (space.isEmpty) {
      return l10n.bookingCheckedInUntil(until);
    }
    return l10n.bookingCheckedInAtUntil(space, until);
  }

  // A reservation may be for another day, so it carries its date. Same
  // day gets the times alone — repeating today's date reads as noise.
  final sameDay = _isSameDay(_printed(format, start), _printed(format, end));
  final from = _hm(format, start);
  final when = sameDay
      ? '${_md(format, start)} $from–$until'
      : '${_md(format, start)} $from → ${_md(format, end)} $until';

  // A period already over when it was booked (same-day attendance,
  // 0116/0122) is recorded, not reserved: say so, or the member looks
  // for an upcoming booking the plan rightly does not show as one.
  if (now != null && !end.isAfter(now)) {
    // English from the catalogue itself, not a second copy inline.
    final words = l10n;
    return space.isEmpty
        ? words.bookingRecordedPastWhen(when)
        : words.bookingRecordedPastSpaceWhen(space, when);
  }
  if (space.isEmpty) {
    return l10n.bookingReservedWhen(when);
  }
  return l10n.bookingReservedSpaceWhen(space, when);
}

/// [instant] on the clock [AppFormat.time] writes it in, so the days compared
/// and the fallbacks are those of the message. A window may arrive in UTC (the
/// rest of a seat between two bookings does), whose own fields are not the
/// hours of the business.
DateTime _printed(AppFormat format, DateTime instant) =>
    format.wall(DateTime.fromMicrosecondsSinceEpoch(instant.microsecondsSinceEpoch, isUtc: true));

/// Hours:minutes of the instant [at] in the time zone the reader's times are
/// in, falling back to a plain 24-hour clock when the locale has no date
/// symbols loaded.
String _hm(AppFormat format, DateTime at) {
  try {
    return format.time(at);
  } on Object {
    // trace-exempt: a formatting fallback is not a failure to report,
    // and this runs on the SUCCESS path where a logged error would read
    // as the booking having gone wrong. domain/ is pure Dart besides —
    // it has no logger to reach for (AGENT_RULES layering).
    return hhmm(_printed(format, at));
  }
}

/// Weekday + short date, with the same guarantee.
String _md(AppFormat format, DateTime at) {
  try {
    return format.shortDate(at);
  } on Object {
    // trace-exempt: same reasoning as _hm above.
    return isoDay(_printed(format, at));
  }
}

/// Local same-day test — `DateUtils` lives in Flutter's material layer
/// and `domain/` is pure Dart (AGENT_RULES layering).
bool _isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
