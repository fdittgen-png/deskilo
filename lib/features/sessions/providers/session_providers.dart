// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- the repository of the business's rooms and practitioners, and the lists their editors read. The Demo
// overrides the repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/kept_unless_refused.dart';
import '../../../core/state/reads.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/clock.dart';
import '../../money/domain/service_item.dart' show onlineServiceIds;
import '../../money/providers/money_providers.dart' show allServicesProvider;
import '../../money/providers/supplier_providers.dart' show shownWithSuppliers;
import '../../workspace/providers/operation_context_providers.dart' show readyWorkspaceContextProvider, selectedWorkspaceClientProvider;
import '../application/session_engagement_commands.dart';
import '../application/session_resource_commands.dart';
import '../application/session_timetable_commands.dart';
import '../data/supabase_practitioner_engagements.dart';
import '../data/supabase_room_booked_spans.dart';
import '../data/supabase_session_booking.dart' show SupabaseSessionPlan;
import '../data/supabase_session_engagements.dart';
import '../domain/practitioner_engagements.dart';
import '../domain/room_booked_span.dart';
import '../domain/session_engagement_choice.dart';
import '../domain/session_leaders.dart';
import '../domain/session_plan.dart';
import '../domain/session_resources.dart';
import '../domain/session_timetable.dart';
import '../domain/weekly_pattern.dart';
import 'recorded_session_providers.dart';
import 'recorded_sessions.dart';
import 'session_resource_providers.dart';

export '../data/in_memory_class_directory.dart' show InMemoryClassDirectory; // #4993
export '../data/in_memory_client_booking.dart' show InMemoryClientBooking; // the desk books a client into a class
export '../data/in_memory_first_class.dart' show FirstClassCaller, InMemoryFirstClass;
export '../data/in_memory_my_sessions.dart' show InMemoryMySessions; // #3634
export '../data/in_memory_place_payments.dart' show InMemoryPlacePayments; // what paid the places of the Demo's rosters
export '../data/in_memory_practitioner_engagements.dart' show InMemoryPractitionerEngagements; // #4352
export '../data/in_memory_session_clients.dart' show InMemorySessionClients; // #3635 #4356
// the studio's customers at the desk: the Demo's answer for the same port
export '../data/in_memory_session_desk_customers.dart' show InMemoryDeskCustomers;
export '../data/in_memory_session_desk_tasks.dart' show InMemorySessionDeskTasks, PassInvoice;
export '../data/in_memory_session_engagements.dart' show HeldSession, InMemorySessionEngagements;
export '../data/in_memory_session_resources.dart' show InMemorySessionResources;
export '../data/in_memory_session_room_hire.dart' show InMemorySessionRoomHire, IssueRoomHire, RoomHireRules, RoomHireStore, RoomRates;
export '../data/in_memory_session_room_reservations.dart'
    show InMemorySessionRoomReservations, KeptRoomReservation, RoomCaller, RoomClass, RoomReservationStore, RoomReserveRules;
// #3635 -- the roster's fake and its values, for the Demo through the same one import
export '../data/in_memory_session_roster.dart' show InMemorySessionRoster;
export '../data/in_memory_session_timetable.dart' show InMemorySessionTimetable;
export '../data/roster_courses.dart' show RosterCourses; // the sessions of courses beside the Demo's rosters
// #3636 -- the Demo's planner week is made from its timetable
export '../data/timetable_session_plan.dart' show TimetableSessionPlan;
export '../domain/appointment_reassign.dart' show AppointmentReassignPort, ReassignedAppointment; // #5348: the Demo's
export '../domain/appointments.dart'; // #3637: the Demo's appointments answer the same port
// #3632 -- what the Demo's book of bookings needs, through the one import the Demo makes of the sessions
export '../domain/my_sessions.dart' show MySessionItem; // #3634: my sessions in Me
export '../domain/appointment_terms.dart';
export '../domain/practitioner_engagements.dart' show EngagementKind, PractitionerEngagement; // #4352: the Demo's seed
export '../domain/roster_payment.dart' show CourseOwed, PlacePaidBy, PlacePaidKind, PlacePayment, SettleHow;
export '../domain/session_analysis_lists.dart';
export '../domain/session_booking.dart';
export '../domain/session_booking_refusal.dart' show SessionBookingRefusal;
// #3631 -- what becomes of a single date of the timetable, as the Demo's seed writes it
export '../domain/session_change_set.dart' show DateChange, DateMoved, DateRestaffed;
export '../domain/session_clients.dart'; // #3635 #4356: the Demo's clients answer the same port
export '../domain/session_desk_customers.dart';
export '../domain/session_desk_tasks.dart' show DeskGiveBackDone, DeskTasksPort; // the Demo's sales answer the same port
export '../domain/session_join_requests.dart'; // the Demo's requests to join a class answer the same port
export '../domain/session_leaders.dart' show LeaderRole, SessionLeader; // who leads a class of the Demo
export '../domain/session_note.dart' show SessionNote; // #5253: the Demo's note
export '../domain/session_places.dart' show SessionPlaces; // where and by whom a service is given, for the Demo
// the Demo's classes that take a room, and its planner, which says how many places are taken
export '../domain/session_plan.dart' show PlannedSession, PlannedSessionState, SessionPlanReader;
// #3631 -- what the Demo's seed builds its rooms, practitioners and timetable from, through the same one import
export '../domain/session_resources.dart' show SessionPractitioner, SessionRoom;
export '../domain/session_room_hire.dart' show RoomHireCharge, RoomHireTerms, SessionRoomHirePort;
export '../domain/session_room_reservations.dart'
    show RoomActor, RoomHoldDetails, RoomPurpose, RoomReservationState, RoomReserveRequest, SessionRoomReservationPort;
export '../domain/session_roster.dart';
export '../domain/session_roster_refusal.dart' show SessionRosterRefusal; // #3635: the self check-in's refusals
export '../domain/session_timetable.dart' show TimetableEntry, TimetableOccurrence, occurrencesOf;
export '../domain/timetable_course.dart' show TimetableCourse;
export 'class_directory_provider.dart';
export 'class_price_providers.dart' show ClassPrice, ClassPricePort, InMemoryClassPrices, classPricePortProvider;
export 'client_booking_providers.dart' show clientBookingPortProvider;
export 'my_course_providers.dart' show mySessionCoursePortProvider;
export 'my_sessions_providers.dart' show mySessionBookingPortProvider, mySessionsRepositoryProvider; // #3634
export 'session_analysis_providers.dart'; // the Demo answers the lists behind the figures on classes
export 'session_booking_providers.dart'
    show appointmentPortProvider, appointmentReassignPortProvider, sessionBookingPortProvider, sessionClientsPortProvider;
export 'session_course_providers.dart'
    show CourseBooked, CourseCancelled, CourseDate, CourseEnrolment, CourseEnrolmentState, SessionCourse, SessionCoursePort,
        sessionCoursePortProvider; // the Demo's courses answer the same port
export 'session_desk_customer_providers.dart' show deskCustomersPortProvider, deskTasksPortProvider;
export 'session_fee_providers.dart'; // the Demo answers the same port
export 'session_holding_providers.dart'; // #3633: what a person holds
export 'session_join_request_providers.dart' show sessionJoinRequestPortProvider;
export 'session_leader_providers.dart' show sessionMaxLeadersProvider; // the Demo refuses what the sheets do not offer
export 'session_note_providers.dart' show sessionNoteSeedProvider; // #5253
// #3639 -- the notices a person chooses, and where the Demo keeps them
export 'session_notice_providers.dart' show InMemorySessionNoticeChoices, sessionNoticeChoicesPortProvider;
export 'session_plan_providers.dart' show InMemorySessionChangeSets, sessionChangeSetPortProvider; // #3636: the drafts
export 'session_product_providers.dart'; // #3633: the products beside the rooms and practitioners
export 'session_resource_providers.dart';
// the rooms reserved: the Demo's reservations answer the same port
export 'session_room_hire_providers.dart' show roomsHiredOutProvider, sessionRoomHirePortProvider;
export 'session_room_reservation_providers.dart' show sessionRoomReservationPortProvider;
export 'session_roster_providers.dart' show sessionRosterPortProvider; // #3635

/// The rooms of [workspaceId], retired ones included, by name.
final sessionRoomsProvider = FutureProvider.family<List<SessionRoom>, String>(
  (ref, workspaceId) => ref.watch(sessionResourceRepositoryProvider).rooms(workspaceId),
  name: 'sessionRoomsProvider',
);

/// The kinds of rooms of [workspaceId] by name, read again whenever a form that offers them opens.
final sessionRoomKindsProvider = FutureProvider.autoDispose.family<List<String>, String>(
  (ref, workspaceId) => ref.watch(sessionResourceRepositoryProvider).roomKinds(workspaceId),
  name: 'sessionRoomKindsProvider',
);

/// #4719 -- the bookings that meet the planned classes of a room, read again whenever the rooms are (a save reads both).
final sessionRoomClashesProvider =
    FutureProvider.autoDispose.family<List<RoomPlaceClash>, ({String workspaceId, String roomId})>((ref, key) {
  final repository = ref.watch(sessionResourceRepositoryProvider);
  final read = ref
      .watch(sessionRoomsProvider(key.workspaceId).future)
      .then((_) => repository.roomPlaceClashes(key.workspaceId, key.roomId));
  return shownWithClients(ref, read, (clashes) => [for (final c in clashes) recordingRoomClash(c)]);
}, name: 'sessionRoomClashesProvider');

/// #4352 -- where a practitioner's engagements are read. The Demo overrides it.
final practitionerEngagementReaderProvider = Provider<PractitionerEngagementReader>(
  (ref) => SupabasePractitionerEngagements(ref.watch(selectedWorkspaceClientProvider)),
);

/// The engagements of a practitioner, read again whenever the practitioners are (a save reads both).
final practitionerEngagementsProvider = FutureProvider.autoDispose
    .family<List<PractitionerEngagement>, ({String workspaceId, String practitionerId})>((ref, key) {
  final reader = ref.watch(practitionerEngagementReaderProvider);
  final read = ref
      .watch(sessionPractitionersProvider(key.workspaceId).future)
      .then((_) => reader.engagements(key.workspaceId, key.practitionerId));
  return shownWithSuppliers(
    ref,
    key.workspaceId,
    read,
    (engagements, suppliers) => [for (final e in engagements) recordingEngagement(e, suppliers)],
  );
}, name: 'practitionerEngagementsProvider');

/// Where the sessions waiting for their engagement are read, and one is chosen. The Demo overrides it.
final sessionEngagementPortProvider = Provider<SessionEngagementPort>(
  (ref) => SupabaseSessionEngagements(ref.watch(selectedWorkspaceClientProvider)),
);

/// The sessions of a business waiting for their engagement, read again whenever the practitioners are (ending an
/// engagement in a practitioner's sheet lists its sessions).
final sessionEngagementsWaitingProvider =
    FutureProvider.autoDispose.family<List<SessionEngagementWaiting>, String>((ref, workspaceId) {
  final port = ref.watch(sessionEngagementPortProvider);
  final read = ref.watch(sessionPractitionersProvider(workspaceId).future).then((_) => port.waiting(workspaceId));
  return shownWithPractitioners(
    ref,
    workspaceId,
    read,
    (waiting, keys) => [for (final s in waiting) recordingEngagementWaiting(s, keys)],
  );
}, name: 'sessionEngagementsWaitingProvider');

/// What the list of waiting sessions does: chooses an engagement.
final sessionEngagementCommandsProvider = Provider<SessionEngagementCommands>(
  (ref) => SessionEngagementCommands(ref.watch(sessionEngagementPortProvider)),
);

/// What the editors of rooms and practitioners do.
final sessionResourceCommandsProvider = Provider<SessionResourceCommands>(
  (ref) => SessionResourceCommands(ref.watch(sessionResourceRepositoryProvider), ref.watch(clockProvider)),
);

/// The timetable's entries of [workspaceId], retired ones included, by weekday and time.
final sessionTimetableProvider = FutureProvider.family<List<TimetableEntry>, String>(
  (ref, workspaceId) => ref.watch(sessionTimetableRepositoryProvider).entries(workspaceId),
  name: 'sessionTimetableProvider',
);

/// The timetable of a business with the names of its services, teachers and rooms as they were read last, null until all of
/// them are; how the reads stand together.
final timetableProvider = Provider.autoDispose
    .family<({AsyncValue<Object?> read, Timetable? timetable}), String>((ref, workspaceId) {
      final entries = keptUnlessRefused(ref.watch(sessionTimetableProvider(workspaceId)));
      final services = keptUnlessRefused(ref.watch(allServicesProvider));
      final rooms = keptUnlessRefused(ref.watch(sessionRoomsProvider(workspaceId)));
      final teachers = ref
          .watch(sessionPractitionersProvider(workspaceId))
          .shownRead(keep: ref.watch(keepsShownPeopleProvider));
      return (
        read: asOneRead([entries, services, rooms, teachers]),
        timetable: switch ((entries.value, services.value, rooms.value, teachers.value)) {
          (final entries?, final services?, final rooms?, final teachers?) => Timetable(
            entries: entries,
            services: {for (final service in services) service.id: service.name},
            onlineServices: onlineServiceIds(services),
            practitioners: teachers,
            rooms: rooms,
          ),
          _ => null,
        },
      );
    });

/// Reads again what of the timetable could not be read or, where nothing failed, all of it.
void retryTimetable(WidgetRef ref, String workspaceId) => repeatReads(ref, [
  sessionTimetableProvider(workspaceId),
  allServicesProvider,
  sessionPractitionersProvider(workspaceId),
  sessionRoomsProvider(workspaceId),
]);
/// Who leads an entry, and with `on` one date of it with its places; null from a server that knows the lead only. Read again
/// with the timetable.
final sessionEntryLeadersProvider = FutureProvider.autoDispose
    .family<EntryLeaders?, ({String workspaceId, String entryId, DateTime? on})>((ref, key) {
  final repository = ref.watch(sessionTimetableRepositoryProvider);
  final read = ref
      .watch(sessionTimetableProvider(key.workspaceId).future)
      .then((_) => repository.leadersOf(key.workspaceId, key.entryId, on: key.on));
  return shownWithPractitioners(ref, key.workspaceId, read, recordingEntryLeaders);
}, name: 'sessionEntryLeadersProvider');

/// #3631 -- how many sessions of an entry ahead somebody booked, by business and entry.
final sessionTimetableBookedAheadProvider = FutureProvider.family<int, ({String workspaceId, String entryId})>(
  (ref, key) => ref
      .watch(sessionTimetableRepositoryProvider)
      .bookedAhead(key.workspaceId, key.entryId, ref.read(clockProvider).now()),
  name: 'sessionTimetableBookedAheadProvider',
);

/// What the timetable's editor does.
final sessionTimetableCommandsProvider = Provider<SessionTimetableCommands>(
  (ref) => SessionTimetableCommands(ref.watch(sessionTimetableRepositoryProvider)),
);

/// #3636 -- where the planner reads a week's sessions. The Demo overrides it.
final sessionPlanReaderProvider = Provider<SessionPlanReader>(
  (ref) => SupabaseSessionPlan(ref.watch(selectedWorkspaceClientProvider)),
);

/// The sessions of a planner's week (the business and the instants it spans, half-open), drafts left out, by start.
final sessionPlanWeekProvider = FutureProvider.autoDispose
    .family<List<PlannedSession>, ({String workspaceId, DateTime from, DateTime to})>(
  (ref, key) => ref.watch(sessionPlanReaderProvider).sessions(key.workspaceId, from: key.from, to: key.to),
  name: 'sessionPlanWeekProvider',
);

/// The classes of the day it is at a business, which a change of the timetable may find begun; none until its clock is known.
final classesOfTodayProvider = FutureProvider.autoDispose.family<List<PlannedSession>, String>((ref, workspaceId) {
  final calendar = ref.watch(readyWorkspaceContextProvider)?.calendar;
  if (calendar == null) return const <PlannedSession>[];
  final day = calendar.dateOf(ref.read(clockProvider).now());
  return ref.watch(
    sessionPlanWeekProvider((
      workspaceId: workspaceId,
      from: calendar.at(day.year, day.month, day.day),
      to: calendar.at(day.year, day.month, day.day + 1),
    )).future,
  );
}, name: 'classesOfTodayProvider');

/// #4690 1b -- where the planner reads when the placed rooms are booked (the Demo overrides the week's read).
final _roomBookedSpansReaderProvider = Provider<RoomBookedSpansReader>(
  (ref) => SupabaseRoomBookedSpans(ref.watch(selectedWorkspaceClientProvider)),
);

/// The booked spans of the placed rooms in a planner's week: one read per week. Only whoever manages the services
/// may read them (DKN01 otherwise): the planner then shows none, and does not ask again.
final roomBookedSpansProvider = FutureProvider.autoDispose
    .family<List<RoomBookedSpan>, ({String workspaceId, DateTime from, DateTime to})>(
      (ref, key) => ref.watch(_roomBookedSpansReaderProvider).spans(key.workspaceId, from: key.from, to: key.to),
      retry: (_, _) => null,
      name: 'roomBookedSpansProvider',
    );
