// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How often a place is booked in the running week, and the next bookings and classes in it: the bookings and the names the
// calendar of the places shows, and the classes the plan shows, never more.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board_core/schedule_board_core.dart' show BoardPeriod, Day;

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/l10n/customer_name_text.dart';
import '../../core/navigation/place_seams.dart';
import '../../core/places/plan_places.dart';
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/settled_value.dart';
import '../../core/time/business_calendar.dart';
import '../../core/time/clock.dart';
import '../../features/money/providers/business_day_provider.dart';
import '../../features/reservations/domain/reservation.dart';
import '../../features/reservations/presentation/widgets/booking_range_text.dart';
import '../../features/reservations/providers/reservation_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../calendar/calendar_address.dart';
import '../desk_calendar/desk_calendar.dart' show bookingTargetId;
import 'place_reach.dart';

/// How far ahead the page looks for what is next, in days.
const int _daysAhead = 14;

/// The day [days] after [day], on the calendar.
DateTime _after(DateTime day, int days) => DateTime(day.year, day.month, day.day + days);

/// The days the page reads: the week that runs, and the days ahead.
({DateTime monday, DateTime nextMonday, DateTime today, DateTime last}) _daysOf(Ref ref) {
  final today = ref.watch(businessDayProvider);
  final monday = _after(today, DateTime.monday - today.weekday);
  return (monday: monday, nextMonday: _after(monday, DateTime.daysPerWeek), today: today, last: _after(today, _daysAhead));
}

/// The bookings that take the place, a part of it or all it is part of, in the months the page looks at, each once.
final _bookingsHere = FutureProvider.autoDispose.family<List<Reservation>, PlaceRef>((ref, place) async {
  final days = _daysOf(ref);
  final months = {for (final day in [days.monday, _after(days.nextMonday, -1), days.last]) monthKeyOf(day)};
  final reads = [for (final month in months) ref.watch(reservationsForMonthProvider(month).future)];
  final reachRead = placeReachOf(ref, place);
  await Future.wait<Object?>([...reads, reachRead]);
  final reach = await reachRead;
  if (reach == null) return const [];
  final byId = {for (final read in reads) for (final booking in await read) booking.id: booking};
  return [
    for (final booking in byId.values)
      if (reach.meets(bookingTargetId(booking))) booking,
  ];
}, retry: (_, _) => null, name: '_bookingsHere');

/// How often the place is booked this week, as the calendar of the place counts it.
final _bookedSaid = FutureProvider.autoDispose.family<PlaceUseSaid?, PlaceRef>((ref, place) async {
  final days = _daysOf(ref);
  final calendar = ref.watch(businessCalendarProvider);
  DateTime at(DateTime day) => businessAt(calendar, day.year, day.month, day.day);
  final from = at(days.monday), to = at(days.nextMonday);
  final count = [
    for (final booking in await ref.watch(_bookingsHere(place).future))
      if ((booking.isActive || booking.status == ReservationStatus.completed) &&
          booking.startsAt.isBefore(to) &&
          booking.endsAt.isAfter(from))
        booking,
  ].length;
  return PlaceUseSaid(
    text: (context) => context.l10n.placeBookingsWeek(count),
    open: (context, _) => unawaited(
      context.push(
        CalendarAddress(
          tab: CalendarTab.places,
          day: Day.fromDate(days.today),
          period: BoardPeriod.week,
          place: place,
        ).location,
      ),
    ),
  );
}, retry: (_, _) => null, name: '_bookedSaid');

/// The bookings of a place.
final PlaceUse bookedHere = PlaceUse(said: _bookedSaid.call, again: _readBookingsAgain);

/// Reads the bookings of the months again.
void _readBookingsAgain(WidgetRef ref) => ref.invalidate(reservationsForMonthProvider);

/// When something from [start] to [end] is, in the business's own time and format.
String _when(BuildContext context, DateTime start, DateTime end) {
  final format = businessClockFormatOf(context);
  return bookingDayAndRangeText(
    context,
    format,
    context.l10n,
    day: format.dates(DateShape.weekdayDate).format(start),
    start: start,
    end: end,
  );
}

/// The bookings of a place that run or are still to come, each by the name the calendar gives it.
final _nextBookings = FutureProvider.autoDispose.family<List<PlaceNext>, PlaceRef>((ref, place) async {
  final now = ref.watch(clockProvider).now();
  final names = ref.watch(memberNamesProvider).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value;
  return [
    for (final booking in await ref.watch(_bookingsHere(place).future))
      if (booking.isActive && booking.endsAt.isAfter(now))
        PlaceNext(
          id: booking.id,
          startsAt: booking.startsAt,
          // a name this person may not read is said by the word the calendar has for it
          title: (context) => customerNameText(context.l10n, names?[booking.memberId]),
          when: (context) => _when(context, booking.startsAt, booking.endsAt),
          at: _placeOf(booking),
        ),
  ];
}, retry: (_, _) => null, name: '_nextBookings');

/// The place [booking] books.
PlaceRef _placeOf(Reservation booking) => (
  kind: (booking.seatId != null
          ? PlaceKind.seat
          : booking.deskId != null
          ? PlaceKind.desk
          : booking.officeId != null
          ? PlaceKind.office
          : PlaceKind.level)
      .name,
  id: bookingTargetId(booking),
);

/// The next bookings of a place.
final PlaceNextSource nextBookingsHere = PlaceNextSource(
  name: 'bookings',
  read: _nextBookings.call,
  again: _readBookingsAgain,
);

/// The classes of the days ahead that take the place, by their name alone, as the plan shows them.
final _nextClasses = FutureProvider.autoDispose.family<List<PlaceNext>, PlaceRef>((ref, place) async {
  final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
  if (workspaceId == null) return const [];
  final now = ref.watch(clockProvider).now(), days = _daysOf(ref), calendar = ref.watch(businessCalendarProvider);
  DateTime at(DateTime day) => businessAt(calendar, day.year, day.month, day.day).toUtc();
  final read = ref.watch(
    placeClassSpansProvider((workspaceId: workspaceId, from: at(days.today), to: at(days.last))).future,
  );
  final reachRead = placeReachOf(ref, place);
  await Future.wait<Object?>([read, reachRead]);
  final reach = await reachRead;
  return [
    for (final span in await read)
      if (reach != null && reach.meets(span.placeId) && span.endsAt.isAfter(now))
        PlaceNext(
          id: 'class-${span.placeId}-${span.startsAt.toUtc().toIso8601String()}',
          startsAt: span.startsAt,
          title: (_) => span.title,
          when: (context) => _when(context, span.startsAt, span.endsAt),
          at: (kind: span.placeKind.name, id: span.placeId),
        ),
  ];
}, retry: (_, _) => null, name: '_nextClasses');

/// The next classes in a place.
final PlaceNextSource nextClassesHere = PlaceNextSource(
  name: 'classes',
  read: _nextClasses.call,
  again: (ref) => ref.invalidate(placeClassSpansProvider),
);
