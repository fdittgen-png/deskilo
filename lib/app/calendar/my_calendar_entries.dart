// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dated rows of a business as entries of a person's calendar. A row with an end lasts as long as it says; money and
// deadlines belong to their day; a message, an alert, a check-in happens at a moment. What happened to a booking that is
// in sight (it was reminded of, checked in, checked out) is said on the booking, once, and not again beside it.
import 'package:schedule_board/schedule_board.dart';

import '../../core/calendar/calendar_item.dart';
import '../../core/calendar/calendar_kind_labels.dart';
import '../../core/calendar/class_role.dart';
import '../../core/i18n/app_format.dart';
import '../../features/calendar/presentation/calendar_entry_words.dart';
import '../../features/events/domain/workspace_event.dart';
import '../../features/reservations/domain/reservation.dart';
import '../../features/sessions/domain/session_booking.dart';
import '../../l10n/app_localizations.dart';

/// A dated row and, where it is about a booking of a place, the booking itself: what a hand changes.
typedef MyEntry = ({CalendarItem item, Reservation? booking});

class MyCalendarEntries {
  const MyCalendarEntries({
    required this.l10n,
    required this.format,
    required this.zone,
    required this.now,
    required this.subject,
    required this.isMine,
    required this.names,
    required this.places,
    required this.bookings,
    required this.waiting,
    required this.noteText,
    required this.actsOf,
  });

  final AppLocalizations l10n;
  final AppFormat format;
  final BoardZone zone;

  /// The time of the business: what is set for later has not happened yet.
  final DateTime now;

  /// The member the calendar is of; an entry about somebody else says about whom.
  final String subject;

  /// Whether that is the person who looks at it.
  final bool isMine;

  /// Member id to name, and place id to name.
  final Map<String, String> names;
  final Map<String, String> places;

  /// The bookings read, by id, and the ids of those a decision is pending on.
  final Map<String, Reservation> bookings;
  final Set<String> waiting;

  /// The text of a message as it is shown.
  final String Function(String body) noteText;

  /// What the person may do to a booking by hand.
  final Set<ItemAct> Function(Reservation booking) actsOf;

  List<BoardItem<MyEntry>> of(Iterable<CalendarItem> items) {
    final shown = {
      for (final item in items)
        if (item.kind == CalendarKind.reservation) ?_bookingOf(item),
    };
    final entries = <CalendarItem>[], happened = <String, List<CalendarItem>>{};
    for (final item in items) {
      final booking = item.kind == CalendarKind.reservation ? null : _bookingOf(item);
      shown.contains(booking) ? (happened[booking!] ??= []).add(item) : entries.add(item);
    }
    return [for (final item in entries) _entry(item, happened[_bookingOf(item)] ?? const [])];
  }

  static String? _bookingOf(CalendarItem item) => switch (item.link) {
    ReservationLink(:final id) => id,
    _ => null,
  };

  BoardItem<MyEntry> _entry(CalendarItem item, List<CalendarItem> happened) {
    final id = _bookingOf(item), booked = item.kind == CalendarKind.reservation;
    final booking = bookings[id], status = _statusOf(item), said = _stateOf(item) ?? '';
    return BoardItem(
      id: '${item.kind.wire}-${item.id}',
      title: _titleOf(item, booking),
      detail: [
        if (happened.isEmpty && status == ItemStatus.confirmed) said,
        for (final part in happened) _happened(part),
        ?_roleOf(item),
        if (item.memberId != subject) ?names[item.memberId],
        if (item.amountCents case final cents?) format.money(cents, currency: item.currency),
      ].where((part) => part.isNotEmpty).join(', '),
      placement: _placementOf(item),
      data: (item: item, booking: booked ? booking : null),
      status: status,
      statusWords: said,
      // a class keeps the hue it has on the timetable, everything else wears that of its family
      tone: item.kind == CalendarKind.session ? item.title : item.kind.group,
      acts: booked && booking != null ? actsOf(booking).difference(const {ItemAct.reassign}) : const {},
    );
  }

  /// How the person leads the class [item]; null where they do not.
  String? _roleOf(CalendarItem item) => switch ((item.role, isMine ? '' : names[subject] ?? '')) {
    (ClassRole.teacher, '') => l10n.calendarSessionYouTeach,
    (ClassRole.organiser, '') => l10n.calendarSessionYouOrganise,
    (ClassRole.teacher, final name) => l10n.sessionLeadersNameTeacher(name),
    (ClassRole.organiser, final name) => l10n.sessionLeadersNameOrganiser(name),
    (null, _) => null,
  };

  /// What happened to a booking, or is set to happen, with its time.
  String _happened(CalendarItem part) {
    final time = format.time(part.at);
    return switch (part.kind) {
      CalendarKind.checkIn => l10n.myReservationsCheckedInAt(time),
      CalendarKind.checkOut => l10n.myReservationsCheckedOutAt(time),
      CalendarKind.reminder when part.at.isAfter(now) => l10n.calendarEntryReminderPlannedAt(time),
      CalendarKind.reminder => l10n.calendarEntryRemindedAt(time),
      _ => '${calendarKindLabel(l10n, part.kind)} $time',
    };
  }

  String _titleOf(CalendarItem item, Reservation? booking) {
    if (item.link is! ReservationLink) return calendarEntryTitle(l10n, item, noteText: noteText);
    final read = booking?.spaceNameFrom(places) ?? '', sent = item.title.trim();
    final place = read.isNotEmpty
        ? read
        : sent.isEmpty || CalendarKind.fromWire(sent) != null
        ? l10n.uxBookingResourceUnavailable
        : sent;
    return [if (item.kind != CalendarKind.reservation) calendarKindLabel(l10n, item.kind), place].join(', ');
  }

  Placement _placementOf(CalendarItem item) {
    final until = item.allDay ? null : item.until;
    if (until != null && until.isAfter(item.at)) return Placement(start: item.at, end: until);
    if (!item.allDay && !item.kind.isMoney && item.kind != CalendarKind.lease) return Placement(start: item.at, end: item.at);
    final day = zone.wallOf(item.at).day;
    return Placement(start: zone.instantOf(day, 0), end: zone.instantOf(day + 1, 0), allDay: true);
  }

  String? _stateOf(CalendarItem item) => switch (SessionBookingState.of(item.status)) {
    SessionBookingState.waiting when item.kind == CalendarKind.session => l10n.sessionBookingWaitingUnnumbered,
    _ => calendarEntryState(l10n, item, waiting: waiting.contains(_bookingOf(item))),
  };

  ItemStatus _statusOf(CalendarItem item) => switch (item.kind) {
    CalendarKind.reservation => switch (item.bookingState) {
      CalendarBookingState.cancelled || CalendarBookingState.released => ItemStatus.cancelled,
      CalendarBookingState.reserved when waiting.contains(_bookingOf(item)) => ItemStatus.waiting,
      _ => ItemStatus.confirmed,
    },
    CalendarKind.session when SessionBookingState.of(item.status).waits => ItemStatus.waiting,
    _ => switch (EventStatus.fromDb(item.status)) {
      EventStatus.pending => ItemStatus.waiting,
      EventStatus.rejected || EventStatus.expired => ItemStatus.cancelled,
      _ => ItemStatus.confirmed,
    },
  };
}
