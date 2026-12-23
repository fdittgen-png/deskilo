// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The courses of a business on one host the person's account names, read, booked and given up through that host's own
// verified client.
import '../../../core/backend/context_clients.dart' show ResolvedWorkspaceHost;
import '../../../core/data/host_read.dart';
import '../../../core/data/host_read_rpc.dart';
import '../domain/session_courses.dart';
import 'supabase_session_courses.dart';

/// The courses of the host of one source.
class HostSessionCourses implements SessionCoursePort {
  HostSessionCourses(this._source, this._hostOf);

  final PersonalSource _source;
  final Future<ResolvedWorkspaceHost> Function(PersonalSource source) _hostOf;

  /// Runs [call] on the host, and gives the host back whatever the answer.
  Future<T> _on<T>(Future<T> Function(SessionCoursePort port) call) async {
    final host = await verifiedPersonalHost(_hostOf, _source);
    try {
      return await call(SupabaseSessionCourses(host.client));
    } finally {
      host.lease?.release();
    }
  }

  @override
  Future<List<SessionCourse>> courses(String workspaceId, {String? memberId}) =>
      _on((port) => port.courses(workspaceId, memberId: memberId));

  @override
  Future<CourseBooked> book(
    String workspaceId, {
    required String requestId,
    required String courseSeriesId,
    required String memberId,
    required int agreedMinor,
  }) => _on(
    (port) => port.book(
      workspaceId,
      requestId: requestId,
      courseSeriesId: courseSeriesId,
      memberId: memberId,
      agreedMinor: agreedMinor,
    ),
  );

  @override
  Future<CourseCancelled> cancel(
    String workspaceId, {
    required String requestId,
    required String enrolmentId,
  }) => _on(
    (port) => port.cancel(
      workspaceId,
      requestId: requestId,
      enrolmentId: enrolmentId,
    ),
  );
}
