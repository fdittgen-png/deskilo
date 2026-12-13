// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3639 -- what the Demo's person was told about the classes they hold, as the server tells it once each: their place
// in Yoga flow is booked, and a place in Pilates came to them from the waiting list when someone cancelled. Each entry
// names the session and its times (the Demo's own classes, on the business's clock) and opens Classes on it.
import '../../../features/events/domain/workspace_event.dart';
import '../../time/calendar_days.dart';
import '../data/event_repository.dart';
import '../demo_clock.dart' show demoAt, demoDateOf;

WorkspaceEvent _told(
  EventType type,
  String session,
  DateTime start,
  int daysAgo,
  DateTime now,
) => WorkspaceEvent(
  id: 'demo-session-notice-$session',
  workspaceId: 'ws-1',
  type: type,
  action: EventAction.created,
  actorMemberId: 'member-1',
  subjectMemberId: 'member-1',
  payload: {
    'notice_id': 'demo-notice-$session',
    'session_id': 'demo-session-$session',
    'starts_at': start.toUtc().toIso8601String(),
    'ends_at': start.add(const Duration(hours: 1)).toUtc().toIso8601String(),
  },
  status: EventStatus.applied,
  createdAt: addCalendarDays(now, -daysAgo),
);

/// Adds the session notices of the Demo's person to the Demo's [events].
void seedDemoSessionNotices(FakeEventRepository events, DateTime now) {
  final day = demoDateOf(now);
  events.events
    ..add(
      _told(
        EventType.sessionBooked,
        'yoga-2',
        demoAt(day.year, day.month, day.day + 2, 9),
        1,
        now,
      ),
    )
    ..add(
      _told(
        EventType.sessionBooked,
        'pilates-5',
        demoAt(day.year, day.month, day.day + 5, 18),
        0,
        now,
      ),
    );
}
