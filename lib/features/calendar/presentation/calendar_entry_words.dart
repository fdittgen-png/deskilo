// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a dated entry of a business is called and in which state it is, on every calendar that shows one. The server sends
// facts and its own words for them (`type.action`); no reader sees those.
import '../../../core/calendar/calendar_item.dart';
import '../../../core/calendar/calendar_kind_labels.dart';
import '../../../l10n/app_localizations.dart';
import '../../events/domain/workspace_event.dart';
import '../../events/presentation/event_labels.dart';

/// [item] in a few words. Where a booking is, only the caller knows better than the row: it carries the label the place
/// had, or none. [noteText] turns the stored text of a message into the one shown.
String calendarEntryTitle(AppLocalizations l10n, CalendarItem item, {required String Function(String body) noteText}) =>
    switch (item.kind) {
      CalendarKind.message => item.body.isEmpty ? item.title : noteText(item.body),
      CalendarKind.event => l10n.calendarEventTitle(_eventWords(l10n, item)),
      CalendarKind.validation when item.decisionAccepted => l10n.calendarValidationValidated(_typeWords(l10n, item)),
      CalendarKind.validation => l10n.calendarValidationRefused(_typeWords(l10n, item)),
      CalendarKind.due => l10n.calendarDueTitle(item.title),
      CalendarKind.scheduled => l10n.calendarScheduledTitle(item.title),
      CalendarKind.lease when item.isLeaseNotice => l10n.calendarLeaseNotice(item.title),
      CalendarKind.lease => l10n.calendarLeaseEnd(item.title),
      CalendarKind.session ||
      CalendarKind.project when item.body.isNotEmpty => l10n.calendarSessionInRoom(item.title, item.body),
      _ when item.title.isEmpty => calendarKindLabel(l10n, item.kind),
      _ => item.title,
    };

/// How far [item] is, where it is worth a word; the normal course says nothing. A booking a decision is pending on is
/// [waiting].
String? calendarEntryState(AppLocalizations l10n, CalendarItem item, {required bool waiting}) =>
    item.kind == CalendarKind.reservation
    ? switch (item.bookingState) {
        CalendarBookingState.reserved when waiting => l10n.eventOutcomePending,
        CalendarBookingState.checkedIn => l10n.myReservationsStatusCheckedIn,
        CalendarBookingState.completed => l10n.myReservationsStatusCompleted,
        CalendarBookingState.released => l10n.myReservationsStatusReleased,
        CalendarBookingState.reserved || CalendarBookingState.cancelled || CalendarBookingState.unknown => null,
      }
    : switch (EventStatus.fromDb(item.status)) {
        EventStatus.pending => l10n.calendarEventStatusPending,
        EventStatus.rejected => l10n.calendarEventStatusRejected,
        EventStatus.expired => l10n.calendarEventStatusExpired,
        _ => null,
      };

String _typeWords(AppLocalizations l10n, CalendarItem item) {
  final wire = item.title.split('.').first;
  final type = EventType.values.where((type) => type.dbName == wire).firstOrNull;
  return type == null ? wire : eventTypeLabel(l10n, type);
}

String _eventWords(AppLocalizations l10n, CalendarItem item) {
  final action = item.title.split('.').elementAtOrNull(1) ?? '';
  final done = switch (CalendarVerb.fromWire(action)) {
    CalendarVerb.created => l10n.calendarEventActionCreated,
    CalendarVerb.modified => l10n.calendarEventActionModified,
    CalendarVerb.cancelled => l10n.calendarEventActionCancelled,
    CalendarVerb.submitted => l10n.calendarEventActionSubmitted,
    CalendarVerb.approved => l10n.calendarEventActionApproved,
    CalendarVerb.rejected => l10n.calendarEventActionRejected,
    CalendarVerb.validated => l10n.calendarEventActionValidated,
    CalendarVerb.refused => l10n.calendarEventActionRefused,
    // a verb a newer server writes is shown as written
    CalendarVerb.unknown => action,
  };
  return [_typeWords(l10n, item), if (done.isNotEmpty) done].join(' · ');
}
