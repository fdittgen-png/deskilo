// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Booking a course whole and giving it up, with recovery after a lost answer: one request id per intent (this course for this
// person at this price, this enrolment), kept until the server has answered. Sent again, the server answers the first
// booking instead of booking twice.
import '../../../core/backend/connection_outcome.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/session_courses.dart';

/// How a command about a course ended, with the answer [T] when it was done.
sealed class CourseOutcome<T> {
  const CourseOutcome();
}

/// The server did it and answered.
final class CourseDone<T> extends CourseOutcome<T> {
  const CourseDone(this.answer);

  final T answer;
}

/// The server refused, for the reason [error] names; nothing was booked, given up or charged.
final class CourseRefused<T> extends CourseOutcome<T> {
  const CourseRefused(this.error);

  final Object error;
}

/// The answer never came: the same command can be sent again safely.
final class CourseLost<T> extends CourseOutcome<T> {
  const CourseLost(this.error);

  final Object error;
}

/// Sends what a person does with a course through [_port].
class SessionCourseCommands {
  SessionCourseCommands(
    this._port, {
    this._newId = newRequestId,
    bool Function(Object)? isLost,
  }) : _isLost = isLost ?? leftOutcomeUnknown;

  final SessionCoursePort _port;
  final String Function() _newId;
  final bool Function(Object) _isLost;

  /// The request id of each intent still waiting for its answer.
  final Map<String, String> _pending = {};

  /// Books [course] for [memberId], agreeing to the price it was read with.
  Future<CourseOutcome<CourseBooked>> book(
    String workspaceId, {
    required SessionCourse course,
    required String memberId,
  }) => _run(
    // the price is part of the intent: agreeing to another one is another request
    'book:$workspaceId:${course.id}:$memberId:${course.priceMinor}',
    (id) => _port.book(
      workspaceId,
      requestId: id,
      courseSeriesId: course.id,
      memberId: memberId,
      agreedMinor: course.priceMinor,
    ),
  );

  /// Gives up the place [enrolmentId]: every date still to come.
  Future<CourseOutcome<CourseCancelled>> cancel(
    String workspaceId, {
    required String enrolmentId,
  }) => _run(
    'cancel:$workspaceId:$enrolmentId',
    (id) => _port.cancel(workspaceId, requestId: id, enrolmentId: enrolmentId),
  );

  /// Runs [send] under the request id of [intent], which ends with an answer or a refusal and stays after a lost one.
  Future<CourseOutcome<T>> _run<T>(
    String intent,
    Future<T> Function(String requestId) send,
  ) async {
    final again = _pending.containsKey(intent);
    final id = _pending[intent] ??= _newId();
    try {
      final answer = await send(id);
      _pending.remove(intent);
      return CourseDone(answer);
    } on Object catch (e, st) {
      final lost = _isLost(e) || staysUnknown(e, earlier: again);
      TraceLogger.instance.warn(
        'sessions',
        lost
            ? 'a course command lost its answer'
            : 'a course command was refused',
        error: e,
        stackTrace: st,
      );
      if (lost) return CourseLost(e);
      _pending.remove(intent);
      return CourseRefused(e);
    }
  }
}
