// SPDX-License-Identifier: AGPL-3.0-or-later
import 'feature_when_off_kind.dart';
import 'workspace_feature.dart';

/// What each switch does when it is off, for what a business offers to book: places, the calendar and the kiosk.
const Map<WorkspaceFeature, WhenOff> whenOffPlaces = {
  WorkspaceFeature.calendarValidations: ShownNoMore(
    'the decisions on an event, shown in the calendar at the moment they were taken',
  ),
  WorkspaceFeature.seatDayTimeline: ShownNoMore('the part-filled seat on the plan and the timeline of its day'),
  WorkspaceFeature.badgeSignIn: Refuses(
    ['set_badge_auth_enabled'],
    'the sign-in with a badge and a PIN on a shared tablet',
  ),
  WorkspaceFeature.singleRoomLevelNames: ShownNoMore(
    "the level's name in place of its only room; the room is named again",
  ),
  WorkspaceFeature.calendarTab: ShownNoMore('the calendar and the planner of the sessions, in the menu and in the bar'),
  WorkspaceFeature.seriesBooking: Refuses(
    ['convert_to_series', 'create_series', 'preview_series'],
    'the choice to repeat a reservation by day or by week',
  ),
  WorkspaceFeature.bookForOthers: Refuses(
    ['admin_create_reservation_for', 'check_in_reservation'],
    'the choice of another member when a place is booked',
  ),
  WorkspaceFeature.adminSeatBlocking: Refuses(
    ['set_seat_block'],
    'the action of an administrator that blocks a seat; the owner keeps it',
  ),
  WorkspaceFeature.levelBooking: Refuses(
    ['admin_create_reservation_for', 'create_reservation', 'create_series', 'set_member_level_permission'],
    'the booking of a whole desk, office or level, and the right to it',
  ),
  WorkspaceFeature.adminLevelAssign: Refuses(
    ['admin_create_reservation_for', 'move_reservation', 'update_reservation'],
    'the choice of a member when an administrator books a whole level',
  ),
  WorkspaceFeature.kioskMode: Refuses(
    ['set_member_kiosk'],
    'the accounts for a wall tablet, their settings and the page of the badges',
  ),
  WorkspaceFeature.nfcBadges: KeepsApplying(
    'a card that was given to a member goes on identifying them where a reader types its number; the page of the cards, '
    "the registering of new ones and the tablet's own reading go",
    functions: ['register_my_nfc_badge', 'register_nfc_badge'],
  ),
  WorkspaceFeature.spaceQrCodes: ShownNoMore('the printed codes of the places and the button that scans one'),
  WorkspaceFeature.autoCheckInOut: ShownNoMore(
    'the nightly completion of bookings nobody checked in or out',
    ownSentence: true,
  ),
  WorkspaceFeature.workingHours: KeepsApplying(
    'the stored hours go on applying to bookings and reports; only the page that edits them goes',
    functions: ['set_booking_rule'],
  ),
  WorkspaceFeature.deletionRequests: KeepsApplying(
    'a request that was already made still waits for its decision; only the button that asks for a new one goes',
    functions: ['request_reservation_deletion'],
  ),
  WorkspaceFeature.planObjectDelete: Refuses(
    ['delete_plan_object'],
    'the deletion of a place that past bookings name',
  ),
  WorkspaceFeature.bookingPolicies: KeepsApplying(
    'the stored limits on past bookings, minutes and check-outs go on applying; only the page that edits them goes',
    functions: ['set_booking_rule'],
  ),
  WorkspaceFeature.bookingGate: ShownNoMore('the closed days and hours marked before a person chooses a time'),
  WorkspaceFeature.nfcSeatTags: ShownNoMore("the tag field of a seat and the reading of a chair's tag"),
  WorkspaceFeature.qrBadges: Refuses(
    ['issue_member_badge', 'issue_my_badge'],
    'the button that issues and prints a badge with a QR code',
  ),
  WorkspaceFeature.kioskMemberPhotos: ShownNoMore('the photo of the member on the receipt of the kiosk'),
  WorkspaceFeature.planMemberPhotos: ShownNoMore('the photo of a member on the floor plan; the initial stays'),
  WorkspaceFeature.calendarHub: ShownNoMore(
    'everything in my calendar that is not a booking, and the notices kept there',
  ),
  WorkspaceFeature.calendarViews: ShownNoMore('the day, week and month of my calendar; the list stays'),
  WorkspaceFeature.spaceRental: Refuses(
    ['set_price_rule_fallback_v1', 'site_rental_book_v1', 'space_rental_book_series_v1', 'space_rental_book_v2'],
    'the rental of a place to a customer and its prices',
  ),
  WorkspaceFeature.memberAbsences: Refuses(
    ['absence_extend_v1', 'absence_report_v1', 'absence_request_v1', 'absence_return_v1', 'absence_withdraw_v1'],
    'the pages where a person asks for time off, and who is away in the classes and appointments',
  ),
  WorkspaceFeature.calendarFileExport: ShownNoMore("the file of a booking for the member's own calendar"),
  WorkspaceFeature.memberGettingStarted: ShownNoMore('the card that suggests a new member their next step'),
  WorkspaceFeature.placeFeedback: Refuses(
    ['set_favorite', 'set_rating'],
    'the favourites of a member and the stars of a place',
  ),
  WorkspaceFeature.meetingRooms: Refuses(
    ['reservations_resource_gate'],
    'the kind of place that is a meeting room, with its own slot',
  ),
  WorkspaceFeature.parking: Refuses(
    ['reservations_resource_gate'],
    'the parking area with its slots, on the plan and in the bookings',
  ),
  WorkspaceFeature.externalRooms: Refuses(
    ['save_room_rental_v1', 'set_level_kind_v1', 'set_room_rental_audience_v1', 'set_room_rental_fees_v1'],
    'the rented rooms with their period, their people and their fees',
  ),
  WorkspaceFeature.planDecor: KeepsApplying(
    'the walls and furniture already drawn stay on the plan; only the tool that draws them goes',
  ),
  WorkspaceFeature.placeBooking: Refuses(
    [
      'admin_create_reservation_for', 'convert_to_series', 'create_reservation', 'create_reservation_once',
      'create_series', 'kiosk_act', 'move_reservation', 'preview_series', 'sell_credit', 'sell_guest_pass',
      'site_rental_book_v1',
    ],
    'the plan, the reservations and every page about places',
  ),
  WorkspaceFeature.kioskEnrolment: Refuses(
    ['enrol_kiosk_device_v1'],
    'the page that enrols a device as a kiosk; a badge then signs in from any device',
  ),
};
