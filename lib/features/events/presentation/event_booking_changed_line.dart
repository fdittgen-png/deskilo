// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person is told when the desk moved their booking or gave it new times: who did it, and the place and the times
// before and now.
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/workspace_event.dart';

/// The sentence of a booking changed by somebody else, or null when [event] is any other change (a check-in, a change by
/// the person themselves) or [format] is not known here. [targets] names the places by their id.
String? bookingChangedLine(
  AppLocalizations l10n,
  WorkspaceEvent event,
  String actor,
  Map<String, String> targets,
  AppFormat? format,
) {
  final before = event.payload['moved_from'];
  if (format == null || before is! Map || event.actorMemberId == event.subjectMemberId) return null;
  final from = _placeAndTimes(before, targets, format);
  final now = _placeAndTimes(event.payload, targets, format);
  return from == null || now == null ? null : l10n.eventReservationMovedBy(actor, from, now);
}

/// The place and the times [booking] names, as "S11, 30 Dec 2026, 08:00–12:00"; the times alone for a place that has no
/// name here. Null without times.
String? _placeAndTimes(Map<Object?, Object?> booking, Map<String, String> targets, AppFormat format) {
  final starts = DateTime.tryParse('${booking['starts_at']}');
  final ends = DateTime.tryParse('${booking['ends_at']}');
  if (starts == null || ends == null) return null;
  final place = targets['${booking['seat_id'] ?? booking['desk_id'] ?? booking['office_id'] ?? booking['level_id']}'];
  return [
    if (place != null && place.isNotEmpty) place,
    format.date(starts),
    '${format.time(starts)}–${format.time(ends)}',
  ].join(', ');
}
