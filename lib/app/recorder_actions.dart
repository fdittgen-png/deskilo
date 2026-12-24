// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every step, command and result the task recorder may write down, put
// together where the app is assembled: each feature owns its own names and
// says what they may carry, the recorder reads the whole list and imports
// none of the features.
//
// The list is finite, lives in code and is a compile-time constant, because a
// file is read against it without a scope at hand. A recording that names an
// action this build does not know is not executed or guessed at: the codec
// turns that step into an "unrecorded" one and marks the recording as not
// runnable. Remote input can never add an action, a field or a result.
import 'package:deskilo_task_recording/action_catalogue.dart';

import '../core/booking/reservation_outcomes.dart';
import '../core/observe/task_ids.dart';
import '../features/calendar/domain/calendar_tasks.dart';
import '../features/events/domain/decision_tasks.dart';
import '../features/reservations/domain/booking_tasks.dart';
import '../features/task_recorder/domain/page_catalogue.dart';
import '../features/task_recorder/domain/registry_ui.dart';
import '../features/task_recorder/domain/safe_payload.dart';
import '../features/workspace/domain/workspace_tasks.dart';

export '../features/calendar/domain/calendar_tasks.dart'
    show calendarAllKinds, calendarKindKeys;
export '../features/events/domain/decision_tasks.dart'
    show validationDefaultRule, validationRuleKeys;
export '../features/reservations/domain/booking_field.dart';
export '../features/workspace/domain/workspace_feature_keys.dart';
export '../features/workspace/domain/workspace_tasks.dart'
    show workspacePermissionKeys;

/// Every surface, by the name the recorder knows it under.
abstract final class RecorderSurfaces {
  static const reserve = BookingSurfaces.reserve;
  static const bookingSheet = BookingSurfaces.bookingSheet;
  static const reservationDetail = BookingSurfaces.reservationDetail;
  static const myReservation = BookingSurfaces.myReservation;
  static const workspaceFeatures = WorkspaceSurfaces.features;
  static const calendar = CalendarSurfaces.view;
  static const eventDecisions = EventSurfaces.decisions;
  static const roles = WorkspaceSurfaces.roles;
  static const validationRules = EventSurfaces.validationRules;
  static const recorderControls = ScreenSurfaces.recorderControls;
  static const anyScreen = ScreenSurfaces.any;
}

/// Every action, by the name the recorder knows it under.
abstract final class RecorderActions {
  static const openReserve = BookingActions.openReserve;
  static const selectDate = BookingActions.selectDate;
  static const selectPeriod = BookingActions.selectPeriod;
  static const switchView = BookingActions.switchView;
  static const selectResource = BookingActions.selectResource;
  static const changeBookingField = BookingActions.changeBookingField;
  static const confirmBooking = BookingActions.confirmBooking;
  static const cancelReview = BookingActions.cancelReview;
  static const viewDetails = BookingActions.viewDetails;
  static const back = NavigationActions.back;
  static const recorderControl = ScreenActions.recorderControl;
  static const selectLevel = BookingActions.selectLevel;
  static const checkIn = BookingActions.checkIn;
  static const checkOut = BookingActions.checkOut;
  static const cancelReservation = BookingActions.cancelReservation;
  static const closeMyReservation = BookingActions.closeMyReservation;
  static const calendarSwitchView = CalendarActions.switchView;
  static const calendarMove = CalendarActions.move;
  static const calendarSelectDay = CalendarActions.selectDay;
  static const calendarFilterKind = CalendarActions.filterKind;
  static const calendarChooseWhose = CalendarActions.chooseWhose;
  static const calendarOpenItem = CalendarActions.openItem;
  static const calendarCancelReservation = CalendarActions.cancelReservation;
  static const decideEvent = EventActions.decide;
  static const uiOpenScreen = ScreenActions.openScreen;
  static const uiTap = ScreenActions.tap;
  static const uiCommitField = ScreenActions.commitField;
  static const uiCommand = ScreenActions.command;
  static const uiOpenWindow = ScreenActions.openWindow;
  static const uiCloseWindow = ScreenActions.closeWindow;
  static const switchFeature = WorkspaceActions.switchFeature;
  static const declineOptIn = WorkspaceActions.declineOptIn;
  static const togglePermission = WorkspaceActions.togglePermission;
  static const saveRole = WorkspaceActions.saveRole;
  static const giveRole = WorkspaceActions.giveRole;
  static const cancelRoleEdit = WorkspaceActions.cancelRoleEdit;
  static const saveValidationRule = EventActions.saveValidationRule;
  static const cancelValidationRule = EventActions.cancelValidationRule;
}

/// Every result, by the name the recorder knows it under.
abstract final class RecorderOutcomes {
  static const bookingConfirmed = BookingOutcomes.confirmed;
  static const bookingRequested = BookingOutcomes.requested;
  static const seriesBooked = BookingOutcomes.seriesBooked;
  static const bookingRefused = BookingOutcomes.refused;
  static const bookingUnknown = BookingOutcomes.unknown;
  static const checkedIn = ReservationOutcomes.checkedIn;
  static const checkedOut = ReservationOutcomes.checkedOut;
  static const cancelled = ReservationOutcomes.cancelled;
  static const reservationRefused = ReservationOutcomes.refused;
  static const reservationUnknown = ReservationOutcomes.unknown;
  static const eventDecided = EventOutcomes.decided;
  static const eventNotConfirmed = EventOutcomes.notConfirmed;
  static const commandDone = ScreenOutcomes.commandDone;
  static const commandPending = ScreenOutcomes.commandPending;
  static const commandRefused = ScreenOutcomes.commandRefused;
  static const commandUnknown = ScreenOutcomes.commandUnknown;
  static const settingSaved = SettingOutcomes.saved;
  static const settingNotSaved = SettingOutcomes.notSaved;
  static const settingUnknown = SettingOutcomes.unknown;
  static const settingPending = SettingOutcomes.pending;
}

/// The list this build records against.
const ActionRegistry recorderRegistry = ActionRegistry(
  contractVersion: actionContractVersion,
  surfaces: [
    ...bookingSurfaces,
    ...workspaceSurfaces,
    ...calendarSurfaces,
    ...eventSurfaces,
    ...uiSurfaces,
  ],
  actions: [
    ...bookingActionSpecs,
    ActionSpec(
      NavigationActions.back,
      surface: ScreenSurfaces.anyNavigation,
      kind: ActionKind.back,
    ),
    ...workspaceActionSpecs,
    ...calendarActionSpecs,
    ...eventActionSpecs,
    ...uiActionSpecs,
    ActionSpec(
      ScreenActions.recorderControl,
      surface: ScreenSurfaces.recorderControls,
      kind: ActionKind.select,
    ),
  ],
  outcomes: [
    ...bookingOutcomeSpecs,
    OutcomeSpec(
      SettingOutcomes.saved,
      state: ObservationState.confirmed,
    ),
    OutcomeSpec(
      SettingOutcomes.notSaved,
      state: ObservationState.refused,
      payloadFields: {'refusal'},
    ),
    OutcomeSpec(
      SettingOutcomes.unknown,
      state: ObservationState.outcomeUnknown,
    ),
    OutcomeSpec(SettingOutcomes.pending, state: ObservationState.pending),
    ...eventOutcomeSpecs,
    ...uiOutcomeSpecs,
  ],
  prerequisites: [
    PrerequisiteSpec('signed_in'),
    PrerequisiteSpec('workspace_member'),
    PrerequisiteSpec(
      'starts_on',
      values: {
        RecorderSurfaces.reserve,
        RecorderSurfaces.bookingSheet,
        RecorderSurfaces.reservationDetail,
        RecorderSurfaces.myReservation,
        RecorderSurfaces.workspaceFeatures,
        RecorderSurfaces.calendar,
        RecorderSurfaces.roles,
        RecorderSurfaces.validationRules,
      },
    ),
    PrerequisiteSpec('bookable_place'),
  ],
  safeFields: safeFields,
  acceptsPage: isCataloguePage,
  unnamedControl: uiUnkeyed,
);
