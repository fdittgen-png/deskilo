// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person is told when the desk moved their booking or gave it new times: who did it, and the place and the times
// before and now.
import '../../../core/i18n/app_format.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/booking_change_from_json.dart';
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
  if (format == null || event.actorMemberId == event.subjectMemberId) return null;
  final (:before, :now) = bookingChangeOf(event.payload);
  if (before == null || now == null) return null;
  return l10n.eventReservationMovedBy(actor, _words(before, targets, format), _words(now, targets, format));
}

/// [booked] as "S11, 30 Dec 2026, 08:00–12:00"; the times alone for a place that has no name here.
String _words(BookedPlaceAndTimes booked, Map<String, String> targets, AppFormat format) => [
  if (targets[booked.placeId] case final place? when place.isNotEmpty) place,
  format.date(booked.startsAt),
  '${format.time(booked.startsAt)}–${format.time(booked.endsAt)}',
].join(', ');
