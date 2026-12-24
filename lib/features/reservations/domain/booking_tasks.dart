// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person does when booking a place, as the steps, commands and results
// the booking screens report (core/observe/).
// The names are written into kept recordings and guides: one is never changed,
// and a new one is added here, beside the screens that report it.
import 'package:deskilo_task_recording/action_catalogue.dart';

import '../../../core/booking/reservation_outcomes.dart';
import 'booking_field.dart';

/// Where a place is booked and a reservation is looked after.
abstract final class BookingSurfaces {
  static const reserve = 'reservations.reserve';
  static const bookingSheet = 'reservations.booking_sheet';
  static const reservationDetail = 'reservations.reservation_detail';
  static const myReservation = 'reservations.my_reservation';
}

/// What a person does there.
abstract final class BookingActions {
  static const openReserve = 'reservations.open_reserve';
  static const selectDate = 'reservations.select_date';
  static const selectPeriod = 'reservations.select_period';
  static const switchView = 'reservations.switch_view';
  static const selectResource = 'reservations.select_resource';
  static const changeBookingField = 'reservations.change_booking_field';
  static const confirmBooking = 'reservations.confirm_booking';
  static const cancelReview = 'reservations.cancel_review';
  static const viewDetails = 'reservations.view_details';
  static const selectLevel = 'reservations.select_level';
  static const checkIn = 'reservations.check_in';
  static const checkOut = 'reservations.check_out';
  static const cancelReservation = 'reservations.cancel_reservation';
  static const closeMyReservation = 'reservations.close_my_reservation';
}

/// How the booking of a place can end.
abstract final class BookingOutcomes {
  static const confirmed = 'booking.confirmed';
  static const requested = 'booking.requested';
  static const seriesBooked = 'booking.series_booked';
  static const refused = 'booking.refused';
  static const unknown = 'booking.unknown';
}

/// The surfaces and the page each is on, for the app's list of all.
const List<RecorderSurface> bookingSurfaces = [
  RecorderSurface(BookingSurfaces.reserve, page: '/reserve'),
  RecorderSurface(BookingSurfaces.bookingSheet, page: '/reserve'),
  RecorderSurface(BookingSurfaces.reservationDetail, page: '/calendar'),
  RecorderSurface(BookingSurfaces.myReservation, page: '/reserve'),
];

/// What each action may say of itself, how it can end, and how a reader is
/// asked for it: the control it is done with and the words.
const List<ActionSpec> bookingActionSpecs = [
  ActionSpec(
    BookingActions.openReserve,
    surface: BookingSurfaces.reserve,
    kind: ActionKind.navigate,
    ask: 'guideActionOpenReserve',
  ),
  ActionSpec(
    BookingActions.selectDate,
    surface: BookingSurfaces.reserve,
    kind: ActionKind.select,
    control: 'reserve-date-button',
    ask: 'guideActionSelectDate',
    payloadFields: {'date_relation'},
  ),
  ActionSpec(
    BookingActions.selectPeriod,
    surface: BookingSurfaces.reserve,
    kind: ActionKind.select,
    control: 'reserve-window-controls',
    ask: 'guideActionSelectPeriod',
    payloadFields: {'period'},
  ),
  ActionSpec(
    BookingActions.switchView,
    surface: BookingSurfaces.reserve,
    kind: ActionKind.select,
    control: 'reserve-seat-view-switch',
    payloadFields: {'view_mode'},
  ),
  ActionSpec(
    BookingActions.selectResource,
    surface: BookingSurfaces.reserve,
    kind: ActionKind.select,
    ask: 'guideActionSelectResource',
    payloadFields: {'view_mode', 'resource_kind'},
  ),
  ActionSpec(
    BookingActions.changeBookingField,
    surface: BookingSurfaces.bookingSheet,
    kind: ActionKind.fieldCommit,
    controlOf: BookingField.controlOf,
    targets: {'for_whom', 'repeat', 'check_in', 'time', 'accessories'},
  ),
  ActionSpec(
    BookingActions.confirmBooking,
    surface: BookingSurfaces.bookingSheet,
    kind: ActionKind.submit,
    control: 'booking-confirm',
    ask: 'guideActionConfirmBooking',
    payloadFields: {'for_whom', 'repeat', 'check_in'},
    outcomes: {
      BookingOutcomes.confirmed,
      BookingOutcomes.requested,
      BookingOutcomes.seriesBooked,
      BookingOutcomes.refused,
      BookingOutcomes.unknown,
    },
  ),
  ActionSpec(
    BookingActions.cancelReview,
    surface: BookingSurfaces.bookingSheet,
    kind: ActionKind.cancel,
  ),
  ActionSpec(
    BookingActions.viewDetails,
    surface: BookingSurfaces.reservationDetail,
    kind: ActionKind.open,
  ),
  ActionSpec(
    BookingActions.selectLevel,
    surface: BookingSurfaces.reserve,
    kind: ActionKind.select,
  ),
  ActionSpec(
    BookingActions.checkIn,
    surface: BookingSurfaces.myReservation,
    kind: ActionKind.submit,
    outcomes: {
      ReservationOutcomes.checkedIn,
      ReservationOutcomes.refused,
      ReservationOutcomes.unknown,
    },
  ),
  ActionSpec(
    BookingActions.checkOut,
    surface: BookingSurfaces.myReservation,
    kind: ActionKind.submit,
    outcomes: {
      ReservationOutcomes.checkedOut,
      ReservationOutcomes.refused,
      ReservationOutcomes.unknown,
    },
  ),
  ActionSpec(
    BookingActions.cancelReservation,
    surface: BookingSurfaces.myReservation,
    kind: ActionKind.submit,
    outcomes: {
      ReservationOutcomes.cancelled,
      ReservationOutcomes.refused,
      ReservationOutcomes.unknown,
    },
  ),
  ActionSpec(
    BookingActions.closeMyReservation,
    surface: BookingSurfaces.myReservation,
    kind: ActionKind.cancel,
  ),
];

/// What each result means, those of a reservation that exists included.
const List<OutcomeSpec> bookingOutcomeSpecs = [
  OutcomeSpec(
    BookingOutcomes.confirmed,
    state: ObservationState.confirmed,
    payloadFields: {'check_in'},
  ),
  OutcomeSpec(
    BookingOutcomes.requested,
    state: ObservationState.pending,
  ),
  OutcomeSpec(
    BookingOutcomes.seriesBooked,
    state: ObservationState.confirmed,
    payloadFields: {'series_result'},
  ),
  OutcomeSpec(
    BookingOutcomes.refused,
    state: ObservationState.refused,
    payloadFields: {'refusal'},
  ),
  OutcomeSpec(
    BookingOutcomes.unknown,
    state: ObservationState.outcomeUnknown,
  ),
  OutcomeSpec(ReservationOutcomes.checkedIn, state: ObservationState.confirmed),
  OutcomeSpec(ReservationOutcomes.checkedOut, state: ObservationState.confirmed),
  OutcomeSpec(ReservationOutcomes.cancelled, state: ObservationState.confirmed),
  OutcomeSpec(
    ReservationOutcomes.refused,
    state: ObservationState.refused,
    payloadFields: {'refusal'},
  ),
  OutcomeSpec(
    ReservationOutcomes.unknown,
    state: ObservationState.outcomeUnknown,
  ),
];
