// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The seams the app wires in main.dart that the Demo wires the same way: each derives from the Demo business's own
// switches, rights, settings and plan, so the Demo's screens behave as the app's. The Demo runs in its own root
// container (DemoWorkspace): a seam missing here leaves its provider at its default, and the Demo shows less than the
// app (Settings › Devices once listed no board). test/lint/demo_seams_test.dart keeps this list whole.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../app/desk_members/demo_client_record_disposal.dart'
    show clientRecordDisposalFromDemo, clientRecordHoldsFromDemo;
import '../../app/desk_members/demo_client_records.dart' show clientRecordsFromDemo;
import '../../app/desk_members/demo_employment.dart' show employmentFromDemo;
import '../../app/desk_members/demo_whatsapp_groups.dart' show whatsappGroupsFromDemo;
import '../../app/session_wiring.dart'
    show
        biTeacherNamesFromApp,
        classFilterNamesFromDemo,
        placeClassSpansFromDemo,
        planClassInRoomFromApp,
        serviceActivityBusinessFromApp,
        serviceActivityPeopleFromApp,
        serviceActivityRoomsFromApp,
        serviceDepositsFromApp,
        serviceRoomKindsFromApp,
        sessionActivityStartFromApp;
import '../../app/space_rental/place_rate_card.dart' show openPlaceRateCardFromApp;
import '../../app/space_rental/rentable_places.dart' show planPlacesFromApp, rentOutPlacesFromApp;
import '../../app/space_rental/rented_rooms_way.dart' show openRentedRoomsFromApp;
import '../../app/space_rental/room_rate_card.dart' show openRoomRateCardFromApp;
import '../../app/till_wiring.dart'
    show
        cashReasonAccountsEditableFromApp,
        cashReasonIssuersFromApp,
        cashReasonsEditableFromApp,
        counterDocumentChannelFromApp,
        counterSettingsEditorFromApp,
        drawerSettingsFromApp,
        mayLayOutTillsFromApp,
        tillBillsOfferedFromApp,
        tillBusinessFromApp,
        tillLayoutsOnFromApp,
        tillPassKeysFromApp,
        tillPassesOfferedFromApp,
        tillPrinterOnFromApp,
        tillSellingPlaceFromApp,
        tillSessionsFromApp;
import '../../app/whatsapp_groups_wiring.dart'
    show classWhatsappFromApp, conversationWhatsappFromApp, whatsappAudienceChoicesFromApp, whatsappGroupsListFromApp;
import 'seed/demo_practice_seed.dart' show demoPracticeClientName;
import 'seed/demo_session_facts.dart' show demoStudioDaliaMemberId;

/// The till's policies: its sessions, cash reasons, selling place, passes, board places, drawer settings, receipt
/// channel, printer, layouts and the business it prints for. The audience and the active settings are wired beside
/// this list in demo_space_routing.dart, whose imports already reach them.
final List<Override> demoAppSeams = [
  serviceDepositsFromApp, // whether a service asks a deposit of its own
  biTeacherNamesFromApp, // how the figures of the classes name a teacher while the app is filmed
  classFilterNamesFromDemo, // the names a filter on the figures of the classes chooses from
  serviceRoomKindsFromApp, // the kinds of rooms a service chooses from
  serviceActivityBusinessFromApp, // the kinds, the words and the booking rules an activity chooses from
  sessionActivityStartFromApp, // the kinds of activity ticked with the kind of business
  serviceActivityRoomsFromApp, // the rooms an activity names
  serviceActivityPeopleFromApp, // the people an activity names
  planPlacesFromApp, // the plan every field that chooses a place shows
  // #4690 1b in place of placeClassSpansFromApp: the classes on placed rooms from the Demo's own timetable
  placeClassSpansFromDemo,
  planClassInRoomFromApp, // a class planned inside a room's reservation
  openRoomRateCardFromApp, // a room's hire prices, opened from the room
  openPlaceRateCardFromApp, // a place's rental prices, opened from the form that rents it out
  openRentedRoomsFromApp, // the rented rooms, opened from a rental a rented floor refused
  rentOutPlacesFromApp, // the sites and places a rental is offered for
  // #4182 in place of clientRecordsFromApp: the client records in memory, seeded in the practice
  clientRecordsFromDemo,
  // in place of whatsappGroupsFromApp: three groups in memory, in the reference business
  whatsappGroupsFromDemo, whatsappAudienceChoicesFromApp, whatsappGroupsListFromApp,
  conversationWhatsappFromApp, classWhatsappFromApp,
  // in place of employmentFromApp: the employees in memory, seeded in the reference business
  employmentFromDemo(currency: 'EUR', longEmployed: demoStudioDaliaMemberId),
  // in place of clientRecordDisposalFromApp and clientRecordHoldsFromApp: both over the records above
  clientRecordDisposalFromDemo(demoPracticeClientName),
  clientRecordHoldsFromDemo(demoPracticeClientName),
  tillSessionsFromApp,
  tillBillsOfferedFromApp,
  cashReasonsEditableFromApp,
  cashReasonAccountsEditableFromApp,
  cashReasonIssuersFromApp,
  tillSellingPlaceFromApp,
  tillPassKeysFromApp,
  tillPassesOfferedFromApp,
  drawerSettingsFromApp,
  counterDocumentChannelFromApp,
  counterSettingsEditorFromApp,
  tillBusinessFromApp,
  tillPrinterOnFromApp,
  tillLayoutsOnFromApp,
  mayLayOutTillsFromApp,
];
