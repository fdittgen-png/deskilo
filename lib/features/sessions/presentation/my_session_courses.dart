// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The courses in the person's own list: each one entry, in front of the classes, with its dates folded into it. They are read
// from every host whose classes the list shows, and given up on that host.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/course_places.dart';
import '../domain/my_sessions.dart';
import '../domain/my_sessions_list.dart';
import '../domain/session_booking.dart' show SessionBookingState;
import '../providers/my_course_providers.dart';
import '../providers/session_course_providers.dart' show refreshCourses;
import 'my_session_list_row.dart';
import 'session_course_entry.dart';
import 'session_course_words.dart';

/// A course of the person's list: their place in it, the host it was read from, a class of the same business (whose name and
/// clock it shows) and the classes that are its dates.
typedef MyCourse = ({
  CoursePlace place,
  PersonalSource host,
  HostEntry<MySessionItem> of,
  List<HostEntry<MySessionItem>> dates,
});

/// The courses of [shown], a selection of [composed]; none outside the tab of what is still to come.
List<MyCourse> watchMyCourses(
  WidgetRef ref,
  MySessionsComposition composed,
  MySessionsSelection shown,
) {
  if (shown.tab != MySessionsTab.upcoming) return const [];
  final business = <(String, String), HostEntry<MySessionItem>>{
    for (final e in composed.visible)
      if ((shown.source == null || e.source == shown.source) &&
          (shown.workspaceId == null || e.item.workspaceId == shown.workspaceId))
        (e.source, e.item.workspaceId): e,
  };
  return [
    for (final e in business.values)
      if (shown.sourceOf(e.source) case final host?)
        for (final place in coursePlaces(
          ref
                  .watch(
                    myCoursesProvider((
                      source: host,
                      workspaceId: e.item.workspaceId,
                    )),
                  )
                  .settled ??
              const [], // empty-ok: the classes stand one by one until the courses are read
          _heldAmong(composed, e),
        ))
          (
            place: place,
            host: host,
            of: e,
            dates: [
              for (final row in shown.entries)
                if (row.source == e.source &&
                    place.dates.any((d) => d.sessionId == row.item.sessionId))
                  row,
            ],
          ),
  ];
}

/// Whether the person has a place on a session of the business of [of]: not when their only booking of it was given up. The
/// list is read page by page, so a date it does not hold yet counts as theirs.
bool Function(String sessionId) _heldAmong(
  MySessionsComposition composed,
  HostEntry<MySessionItem> of,
) {
  final given = <String>{};
  final held = <String>{};
  for (final e in composed.visible) {
    if (e.source != of.source) continue;
    (e.item.state == SessionBookingState.cancelled ? given : held).add(
      e.item.sessionId,
    );
  }
  return (id) => held.contains(id) || !given.contains(id);
}

/// The entry of [course], with one row for each of its dates.
class MyCourseEntry extends ConsumerWidget {
  const MyCourseEntry({
    super.key,
    required this.course,
    required this.afterChange,
  });

  final MyCourse course;

  /// Called once the course or one of its dates was given up, so that the classes are read again.
  final VoidCallback afterChange;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final of = course.of;
    final clock = CourseClock(ref.watch(appFormatProvider), of.wall);
    final listed = {for (final row in course.dates) row.item.sessionId};
    void changed() {
      refreshCourses(ref.invalidate, of.item.workspaceId);
      afterChange();
    }

    return SessionCourseEntry(
      place: course.place,
      clock: clock,
      business: of.item.workspaceName,
      hue: MeTokens.of(context).sourceHueOf(of.item.workspaceId),
      cancel: () => ref
          .read(mySessionCourseCommandsProvider(course.host))
          .cancel(of.item.workspaceId, enrolmentId: course.place.enrolment.id),
      onCancelled: changed,
      dates: [
        for (final row in course.dates)
          MySessionListRow(
            key: ValueKey('my-session-${row.source}-${row.item.id}'),
            entry: row,
            host: course.host,
            afterChange: changed,
            inCourse: true,
          ),
        // the dates of the pages not read yet are said without an act
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: MeSpace.s6),
          child: CourseDateLines(
            clock: clock,
            dates: [
              for (final d in course.place.dates)
                if (!listed.contains(d.sessionId)) d,
            ],
          ),
        ),
      ],
    );
  }
}
