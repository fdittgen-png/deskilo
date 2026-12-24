// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1881 B — what a person does in the calendar, as the steps it reports: the hub (agenda, week,
// month) and the classic month calendar share one surface, so a guide
// written on one reads on the other where the step exists on both.
//
// What a step keeps: which view, which way the dates moved, how far the
// chosen day is from today, which KIND of entry was filtered or opened,
// and whose calendar it is as mine / someone else's / everyone's — never
// a member, an entry, a name or a date. Opening a reservation is not a
// calendar step: the reservation's own sheet records it (one action, one
// step, wherever it was opened from).
// The names are written into kept recordings and guides: one is never changed,
// and a new one is added here, beside the screens that report it.
import 'package:deskilo_task_recording/action_catalogue.dart';
import 'package:meta/meta.dart';

import '../../../core/booking/reservation_outcomes.dart';

/// The calendar: the hub, or the classic month calendar.
abstract final class CalendarSurfaces {
  static const view = 'calendar.view';
}

/// What a person does there.
abstract final class CalendarActions {
  static const switchView = 'calendar.switch_view';
  static const move = 'calendar.move';
  static const selectDay = 'calendar.select_day';
  static const filterKind = 'calendar.filter_kind';
  static const chooseWhose = 'calendar.choose_whose';
  static const openItem = 'calendar.open_item';
  static const cancelReservation = 'calendar.cancel_reservation';
}

/// The calendar's entry kinds, by their wire names (CalendarKind.wire);
/// pinned to the enum by test/features/task_recorder/calendar_journey_test.
@visibleForTesting
const Set<String> calendarKindKeys = {
  'reservation',
  'checkin',
  'checkout',
  'event',
  'message',
  'invoice',
  'payment',
  'consumption',
  'reminder',
  'due',
  'scheduled',
  'lease',
  'session',
  'validation',
  'project',
};

/// The filter's own target for "every kind".
const String calendarAllKinds = 'all';

/// The surfaces, for the app's list of all.
const List<RecorderSurface> calendarSurfaces = [
  RecorderSurface(CalendarSurfaces.view, page: '/calendar'),
];

/// What each action may say of itself and how it can end.
const List<ActionSpec> calendarActionSpecs = [
  ActionSpec(
    CalendarActions.switchView,
    surface: CalendarSurfaces.view,
    kind: ActionKind.select,
    payloadFields: {'view_mode'},
  ),
  ActionSpec(
    CalendarActions.move,
    surface: CalendarSurfaces.view,
    kind: ActionKind.select,
    payloadFields: {'direction'},
  ),
  ActionSpec(
    CalendarActions.selectDay,
    surface: CalendarSurfaces.view,
    kind: ActionKind.select,
    payloadFields: {'date_relation'},
  ),
  ActionSpec(
    CalendarActions.filterKind,
    surface: CalendarSurfaces.view,
    kind: ActionKind.select,
    targets: {...calendarKindKeys, calendarAllKinds},
    payloadFields: {'switch_to'},
  ),
  ActionSpec(
    CalendarActions.chooseWhose,
    surface: CalendarSurfaces.view,
    kind: ActionKind.select,
    payloadFields: {'calendar_of'},
  ),
  ActionSpec(
    CalendarActions.openItem,
    surface: CalendarSurfaces.view,
    kind: ActionKind.open,
    payloadFields: {'item_kind'},
  ),
  ActionSpec(
    CalendarActions.cancelReservation,
    surface: CalendarSurfaces.view,
    kind: ActionKind.submit,
    payloadFields: {'repeat'},
    outcomes: {
      ReservationOutcomes.cancelled,
      ReservationOutcomes.refused,
      ReservationOutcomes.unknown,
    },
  ),
];
