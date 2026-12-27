// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The courses in the person's own list: read from every host their account names, and given up on that host.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/host_read.dart' show PersonalSource;
import '../../../core/trace/trace_logger.dart';
import '../application/session_course_commands.dart';
import '../data/host_session_courses.dart';
import '../domain/session_courses.dart';
import 'my_sessions_providers.dart' show mySessionsHostProvider;

/// The courses of one host the person's account names; the Demo puts its own.
final mySessionCoursePortProvider =
    Provider.family<SessionCoursePort, PersonalSource>(
      (ref, source) => HostSessionCourses(
        source,
        (s) => ref.read(mySessionsHostProvider)(s),
      ),
    );

/// The commands about courses on one host: one per host, so a lost answer is recovered with the same request id.
final mySessionCourseCommandsProvider =
    Provider.family<SessionCourseCommands, PersonalSource>(
      (ref, source) =>
          SessionCourseCommands(ref.watch(mySessionCoursePortProvider(source))),
    );

/// The person's courses of a business of [PersonalSource]. A host that does not answer them (one of an older release) has
/// none: its classes stay in the list one by one, each with its own act.
final myCoursesProvider = FutureProvider.autoDispose
    .family<List<SessionCourse>, ({PersonalSource source, String workspaceId})>(
      (ref, key) async {
        try {
          return await ref
              .watch(mySessionCoursePortProvider(key.source))
              .courses(key.workspaceId);
        } on Object catch (e, st) {
          TraceLogger.instance.warn(
            'sessions',
            'the courses of a host could not be read',
            error: e,
            stackTrace: st,
          );
          return const [];
        }
      },
      name: 'myCoursesProvider',
    );
