// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Courses read, booked whole and given up on the server. A read is repeated over a dropped connection; a booking and a
// cancellation never are here: the commands send a lost one again under the same request id.
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/data/retry.dart';
import '../domain/session_courses.dart';

/// The [SessionCoursePort] of a signed-in person.
class SupabaseSessionCourses implements SessionCoursePort {
  const SupabaseSessionCourses(this._client);

  final SupabaseClient _client;

  @override
  Future<List<SessionCourse>> courses(
    String workspaceId, {
    String? memberId,
  }) async {
    final rows = await retryTransient(
      'session_courses_v1',
      () => _client.rpc<Object?>(
        'session_courses_v1',
        params: {'p_workspace_id': workspaceId, 'p_member_id': memberId},
      ),
    );
    return [
      for (final row in rows! as List<Object?>) SessionCourse.fromJson(row),
    ];
  }

  @override
  Future<CourseBooked> book(
    String workspaceId, {
    required String requestId,
    required String courseSeriesId,
    required String memberId,
    required int agreedMinor,
  }) async => CourseBooked.fromJson(
    await _client.rpc<Object?>(
      'session_course_book_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_course_series_id': courseSeriesId,
        'p_member_id': memberId,
        'p_agreed_minor': agreedMinor,
      },
    ),
  );

  @override
  Future<CourseCancelled> cancel(
    String workspaceId, {
    required String requestId,
    required String enrolmentId,
  }) async => CourseCancelled.fromJson(
    await _client.rpc<Object?>(
      'session_course_cancel_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_enrolment_id': enrolmentId,
      },
    ),
  );
}
