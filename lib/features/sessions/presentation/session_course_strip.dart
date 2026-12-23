// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The courses the person is in, above the classes they may book: one line each, which opens the course as one entry with its
// dates, what is open and the way to cancel it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/course_places.dart';
import '../domain/session_booking.dart';
import '../providers/session_course_providers.dart';
import 'session_course_entry.dart';
import 'session_course_words.dart';

/// The part of the page's height the lines take at most; more of them scroll, so that the classes stay in view.
const _heightShare = 0.25;

/// What the courses of a person are read by.
typedef _CoursesOf = ({String workspaceId, String? memberId});

/// The course of [session] the person [memberId] is in; null for a class of its own, or while the courses are not read.
SessionCourse? joinedCourseOf(
  WidgetRef ref, {
  required String workspaceId,
  required String memberId,
  required BookableSession session,
}) {
  final id = session.courseSeriesId;
  if (id == null) return null;
  return ref
      .read(
        sessionCoursesProvider((workspaceId: workspaceId, memberId: memberId)),
      )
      .settled
      ?.where((c) => c.id == id && c.joined)
      .firstOrNull;
}

/// The courses among [sessions] the person is in, whose places are [mine] by session.
class SessionCourseStrip extends ConsumerWidget {
  const SessionCourseStrip({
    super.key,
    required this.workspaceId,
    required this.memberId,
    required this.sessions,
    required this.mine,
  });

  final String workspaceId;
  final String memberId;
  final List<BookableSession> sessions;
  final Map<String, MySessionBooking> mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // a business without courses is not asked for them
    if (sessions.every((s) => s.courseSeriesId == null)) {
      return const SizedBox.shrink();
    }
    final key = (workspaceId: workspaceId, memberId: memberId);
    final places = coursePlaces(
      ref.watch(sessionCoursesProvider(key)).settled ??
          const [], // empty-ok: the classes below keep their own acts
      mine.containsKey,
    );
    if (places.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final clock = CourseClock.of(context);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * _heightShare,
      ),
      child: SingleChildScrollView(
        key: const ValueKey('course-strip'),
        child: Column(
          children: [
            for (final place in places)
              ListTile(
                key: ValueKey('course-line-${place.course.id}'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_repeat_outlined),
                title: Text(place.course.title),
                subtitle: Text(
                  [
                    if (place.dates.firstOrNull case final next?)
                      l10n.courseNext(clock.when(next.startsAt)),
                    if (place.dates.isNotEmpty)
                      l10n.courseDatesToCome(place.dates.length)
                    else
                      l10n.courseGivenUp,
                    ?courseMoneyText(l10n, clock.format, place),
                  ].join(' · '),
                ),
                onTap: () => unawaited(
                  showTask<void>(
                    context,
                    size: TaskSize.standard,
                    builder: (_) => _EntrySheet(
                      courses: key,
                      courseId: place.course.id,
                      mine: mine,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The entry of one course, opened from its line.
class _EntrySheet extends ConsumerWidget {
  const _EntrySheet({
    required this.courses,
    required this.courseId,
    required this.mine,
  });

  final _CoursesOf courses;
  final String courseId;
  final Map<String, MySessionBooking> mine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(sessionCoursesProvider(courses)).settled;
    final place = coursePlaces(
      read ??
          const [], // empty-ok: the sheet shows the entry once it is read again
      mine.containsKey,
    ).where((p) => p.course.id == courseId).firstOrNull;
    final clock = CourseClock.of(context);
    return AppFormSheet(
      title: context.l10n.courseLook,
      submitLabel: null,
      onSubmit: () async => null,
      builder: (context, refresh) => [
        if (place != null)
          SessionCourseEntry(
            place: place,
            clock: clock,
            cancel: () => ref
                .read(sessionCourseCommandsProvider)
                .cancel(courses.workspaceId, enrolmentId: place.enrolment.id),
            onCancelled: () {
              refreshCourses(ref.invalidate, courses.workspaceId);
              Navigator.of(context).pop();
            },
            dates: [CourseDateLines(dates: place.dates, clock: clock)],
          ),
      ],
    );
  }
}
