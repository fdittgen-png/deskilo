// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636, #3641 -- facts read from the Demo's session seed (demo_session_seed.dart): the timetable dates
// somebody booked, and what the reference business has set up of its sessions.
import 'demo_session_seed.dart'
    show demoSessionPractitioners, demoSessionProducts, demoSessionRooms, demoSessionTimetable;

/// #3636 -- the dates of the Demo's timetable somebody booked: next week's Thursday class. A published change to that
/// class keeps that date as it was, and the planner names it after Publish (1131).
Map<String, Set<DateTime>> demoSessionBooked(DateTime today) => {
  'demo-timetable-yoga-thursday': {
    DateTime(today.year, today.month, today.day - today.weekday + DateTime.thursday + DateTime.daysPerWeek),
  },
};


/// #3641 -- what the Demo business [workspaceId] has set up of its sessions, as `workspace_setup_status` reads it:
/// who gives them with their hours, a room, the weekly timetable and the passes it sells.
Map<String, bool> demoSessionSetupEvidence(String workspaceId, DateTime today) => {
  'session_practitioners': (demoSessionPractitioners[workspaceId] ?? const []).any(
    (p) => !p.retired && p.hours.isNotEmpty,
  ),
  'session_rooms': (demoSessionRooms[workspaceId] ?? const []).any((r) => !r.retired),
  // #4690 a class room that is a place of the floor plan: Studio Lumière is the Studio office
  'shared_room': (demoSessionRooms[workspaceId] ?? const []).any((r) => !r.retired && r.place != null),
  'session_timetable': (demoSessionTimetable(today)[workspaceId] ?? const []).any((e) => !e.retired),
  'session_passes': (demoSessionProducts[workspaceId] ?? const []).any((p) => p.active),
};
