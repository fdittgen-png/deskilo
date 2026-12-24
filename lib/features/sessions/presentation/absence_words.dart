// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/i18n/app_format.dart';
import '../../../core/time/calendar_days.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/member_absences.dart';

/// Where [absence] stands, in words. What nobody answered is never said to be approved.
String absenceStateWords(AppLocalizations l10n, MemberAbsence absence) => switch (absence.state) {
  AbsenceState.requested => l10n.absenceStateRequested,
  AbsenceState.approved => l10n.absenceStateApproved,
  AbsenceState.declined => absence.unanswered ? l10n.absenceStateUnanswered : l10n.absenceStateDeclined,
  AbsenceState.withdrawn => l10n.absenceStateWithdrawn,
  AbsenceState.inForce => l10n.absenceStateInForce,
  AbsenceState.ended => l10n.absenceStateEnded,
  AbsenceState.away || AbsenceState.unknown => l10n.absenceAway,
};

/// The word of a reason.
String absenceKindWords(AppLocalizations l10n, AbsenceKind kind) => switch (kind) {
  AbsenceKind.leave => l10n.absenceKindLeave,
  AbsenceKind.sick => l10n.absenceKindSick,
  AbsenceKind.other => l10n.absenceKindOther,
};

/// How a part of a day is called.
String absencePartWords(AppLocalizations l10n, AbsencePart part) => switch (part) {
  AbsencePart.day => l10n.absencePartDay,
  AbsencePart.morning => l10n.absencePartMorning,
  AbsencePart.afternoon => l10n.absencePartAfternoon,
};

/// Whether [instant] is a midnight on the business's clock, so a day begins or ends there.
bool _midnight(AppFormat format, DateTime instant) {
  final wall = format.wall(instant);
  return wall.hour == 0 && wall.minute == 0;
}

/// The time of [absence] on the business's clock: its days, its hours where it takes a part of a day, or since when.
String absenceWhen(AppLocalizations l10n, AppFormat format, MemberAbsence absence) {
  final days = format.dates(DateShape.weekdayDate);
  String at(DateTime instant) => '${days.format(format.wall(instant))} ${format.time(instant)}';
  final from = absence.startsAt;
  final to = absence.endsAt;
  if (to == null) return l10n.absenceSince(at(from));
  // the last day that is taken: an absence of whole days ends where the next day begins
  final last = _midnight(format, to) ? addCalendarDays(format.wall(to), -1) : format.wall(to);
  final oneDay = days.format(format.wall(from)) == days.format(last);
  if (_midnight(format, from) && _midnight(format, to)) {
    return oneDay ? days.format(last) : '${days.format(format.wall(from))} – ${days.format(last)}';
  }
  return oneDay ? '${at(from)} – ${format.time(to)}' : '${at(from)} – ${at(to)}';
}
