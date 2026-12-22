// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a room held: when, what for, and who it is for, as each reader may know it. Whoever may only see that the
// room is taken reads "taken" and the hours, and nothing that hints at more.
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/session_room_reservations.dart';

/// What [purpose] is called; '' for one this app does not know.
String roomPurposeWords(AppLocalizations l10n, RoomPurpose? purpose) => switch (purpose) {
  RoomPurpose.business => l10n.sessionRoomPurposeBusiness,
  RoomPurpose.ownWork => l10n.sessionRoomPurposeOwnWork,
  RoomPurpose.notBookable => l10n.sessionRoomPurposeNotBookable,
  null => '',
};

/// From [from] to [to] on the business's clock ([format]): the hours when both fall on one day by [dateOf], with
/// [day] in front when asked for; else both days and hours.
String roomHoursWords(
  AppFormat format,
  DateTime from,
  DateTime to, {
  required DateTime Function(DateTime instant) dateOf,
  bool day = false,
}) {
  // an end at midnight belongs to the day before it
  final oneDay = dateOf(from) == dateOf(to.subtract(const Duration(microseconds: 1)));
  String withDay(DateTime at) => format.datesAndTime(DateShape.weekdayMonthDay, at);
  return oneDay
      ? '${day ? withDay(from) : format.time(from)} – ${format.time(to)}'
      : '${withDay(from)} – ${withDay(to)}';
}

/// What a hold is to its reader: the practitioner it is for, or that the room is blocked or simply taken.
String roomHoldTitle(AppLocalizations l10n, RoomHold hold) => switch (hold.details) {
  null => l10n.sessionRoomHoldTaken,
  RoomHoldDetails(purpose: RoomPurpose.notBookable) => l10n.sessionRoomPurposeNotBookable,
  RoomHoldDetails(:final practitioner) when practitioner.isNotEmpty => practitioner,
  _ => l10n.sessionRoomHoldTaken,
};

/// What else its reader may know of a hold, one line each: what for, the note, and that it still waits.
List<String> roomHoldLines(AppLocalizations l10n, RoomHold hold) => switch (hold.details) {
  null => const [],
  final d => [
    if (d.purpose != RoomPurpose.notBookable && d.purpose != null) roomPurposeWords(l10n, d.purpose),
    if (d.note.isNotEmpty) d.note,
    if (d.state == RoomReservationState.requested) l10n.sessionRoomHoldWaits,
  ],
};

/// A hold as a screen reader says it: the room, what it is to the reader, and its hours.
String roomHoldSpoken(AppLocalizations l10n, RoomHold hold, String hours) =>
    [hold.room, roomHoldTitle(l10n, hold), hours, ...roomHoldLines(l10n, hold)].join(', ');
