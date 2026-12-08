// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2868 (ADR 0047 §3) -- the bookings process's levels, lowest first: each adds its features to the ones below it.
// Data only; the rules that read it are setup_level_rules.dart.
import '../setup_level.dart';
import '../workspace_feature.dart';

/// The bookings levels, lowest first.
const List<SetupLevel> bookingsLevels = [
  // #3550 — a business without places (a studio, a practice, a salon)
  // books none: its kind's profile chooses this level.
  SetupLevel('none', features: {}),
  SetupLevel(
    'simple',
    features: {
      // #3550 — a business with places books them from the first level, with the place
      // features a new space has on that sat in other processes' levels (a level is
      // reached only when all its features are on).
      WorkspaceFeature.placeBooking,
      WorkspaceFeature.singleRoomLevelNames,
      WorkspaceFeature.placeFeedback,
      WorkspaceFeature.workingHours,
      WorkspaceFeature.bookingPolicies,
      WorkspaceFeature.bookingGate,
      WorkspaceFeature.seriesBooking,
      WorkspaceFeature.bookForOthers,
      WorkspaceFeature.seatDayTimeline,
      WorkspaceFeature.calendarFileExport,
      WorkspaceFeature.spaceQrCodes,
      WorkspaceFeature.planObjectDelete,
      WorkspaceFeature.planDecor,
    },
  ),
  SetupLevel(
    'resources',
    features: {
      // #3550 — place features a new space starts without.
      WorkspaceFeature.guestParticipation,
      WorkspaceFeature.planMemberPhotos,
      WorkspaceFeature.levelBooking,
      WorkspaceFeature.meetingRooms,
      WorkspaceFeature.parking,
      WorkspaceFeature.externalRooms,
      WorkspaceFeature.spaceRental, // #4690 a place rented out to a customer
      WorkspaceFeature.adminLevelAssign,
      WorkspaceFeature.adminSeatBlocking,
      WorkspaceFeature.multiSite,
      WorkspaceFeature.publicHolidays,
      WorkspaceFeature.holidayImport,
    },
  ),
  SetupLevel(
    'measured',
    features: {
      WorkspaceFeature.autoCheckInOut,
      WorkspaceFeature.capacityKpi,
      WorkspaceFeature.kioskMode,
      WorkspaceFeature.nfcBadges,
      WorkspaceFeature.nfcSeatTags,
      WorkspaceFeature.qrBadges,
      WorkspaceFeature.kioskMemberPhotos,
      WorkspaceFeature.badgeSignIn,
      WorkspaceFeature.kioskEnrolment,
    },
  ),
];
