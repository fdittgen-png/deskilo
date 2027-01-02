// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3632 (studio S3) -- booking and cancelling, with recovery after a lost answer: one request id per intent (this
// session for this person, this booking), kept until the server has answered. A dropped connection leaves it held, so
// the next attempt resends the same id and gets the first answer (1078 replays it) instead of a second booking. An
// answer or a refusal ends the intent; the next tap is a new one.
import '../../../core/backend/connection_outcome.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/appointment_terms.dart';
import '../domain/appointments.dart';
import '../domain/session_booking.dart';
import '../domain/session_clients.dart';

/// The outcome of a booking command: the server's [answer], or [refused] with its code and detail, or [lost] when the
/// answer never came (the same command can be sent again safely).
sealed class SessionCommandOutcome {
  const SessionCommandOutcome();
}

final class SessionCommandDone extends SessionCommandOutcome {
  const SessionCommandDone(this.answer);

  final SessionBookingAnswer answer;
}

final class SessionCommandRefused extends SessionCommandOutcome {
  const SessionCommandRefused(this.error);

  /// The server's refusal, worded by the feature's refusal table.
  final Object error;
}

final class SessionCommandLost extends SessionCommandOutcome {
  const SessionCommandLost(this.error);

  final Object error;
}

class SessionBookingCommands {
  SessionBookingCommands(
    this._port, {
    this._appointments,
    this._clients,
    this._newId = newRequestId,
    bool Function(Object)? isLost,
  }) : _isLost = isLost ?? leftOutcomeUnknown;

  final SessionBookingPort _port;

  /// What cancelling [bookingId] now does to the money; null when it could not be read, which the question then says.
  Future<CancelTerms?> cancelTerms(String workspaceId, {required String bookingId}) async {
    try {
      return switch (_port) {
        final CancelTermsPort port => await port.cancelTerms(workspaceId, bookingId: bookingId),
        _ => null,
      };
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'the terms of a cancellation were not read', error: e, stackTrace: st);
      return null;
    }
  }

  /// #3637 -- where appointments are booked, read when one is (a page of classes alone never builds it); null where
  /// nothing books them.
  final AppointmentPort Function()? _appointments;

  /// #4356 -- where an appointment is booked for a client, read when one is; null where nothing books for a client.
  final SessionClientsPort Function()? _clients;
  final String Function() _newId;
  final bool Function(Object) _isLost;

  /// The request id of each intent still waiting for its answer.
  final Map<String, String> _pending = {};

  /// Whether [intent] was sent and its answer lost: the page offers to send it again.
  bool awaitsAnswer(String intent) => _pending.containsKey(intent);

  Future<SessionCommandOutcome> book(String workspaceId, {required String sessionId, required String memberId}) =>
      _run(
        'book:$sessionId:$memberId',
        (id) => _port.book(workspaceId, requestId: id, sessionId: sessionId, memberId: memberId),
      );

  /// #3637 -- the free time starting at [startsAt] of [serviceId] for [memberId], with [practitionerId] or, null,
  /// anyone: one intent per service, practitioner, time and person. A time no longer free is refused with the next free
  /// times in its detail ([nextFreeTimesOf]).
  Future<SessionCommandOutcome> bookAppointment(
    String workspaceId, {
    required String serviceId,
    String? practitionerId,
    required DateTime startsAt,
    required String memberId,
  }) {
    final port = (_appointments ?? (throw StateError('no appointment port')))();
    return _run(
      'appointment:$serviceId:${practitionerId ?? ''}:${startsAt.toUtc().toIso8601String()}:$memberId',
      (id) async => (await port.book(
        workspaceId,
        requestId: id,
        serviceId: serviceId,
        practitionerId: practitionerId,
        startsAt: startsAt,
        memberId: memberId,
      )).booking,
    );
  }

  /// #3637 -- the appointment [bookingId] moved to the free time starting at [startsAt] with [practitionerId] or, null,
  /// anyone: one intent per booking and time. Refused with the next free times as a booking is.
  Future<SessionCommandOutcome> rescheduleAppointment(
    String workspaceId, {
    required String bookingId,
    String? practitionerId,
    required DateTime startsAt,
  }) {
    final port = (_appointments ?? (throw StateError('no appointment port')))();
    return _run(
      'move:$bookingId:${practitionerId ?? ''}:${startsAt.toUtc().toIso8601String()}',
      (id) async => (await port.reschedule(
        workspaceId,
        requestId: id,
        bookingId: bookingId,
        practitionerId: practitionerId,
        startsAt: startsAt,
      )).booking,
    );
  }

  /// #4356 -- the free time starting at [startsAt] of [serviceId] with [practitionerId], booked for [client] by staff or
  /// the practitioner: one intent per service, practitioner, time and client. The server checks who may book with whom.
  Future<SessionCommandOutcome> bookForClient(
    String workspaceId, {
    required String serviceId,
    required String practitionerId,
    required DateTime startsAt,
    required ClientChoice client,
  }) {
    final port = (_clients ?? (throw StateError('no clients port')))();
    return _run(
      'client:$serviceId:$practitionerId:${startsAt.toUtc().toIso8601String()}:${client.intent}',
      (id) async => (await port.bookForClient(
        workspaceId,
        requestId: id,
        serviceId: serviceId,
        practitionerId: practitionerId,
        startsAt: startsAt,
        client: client,
      )).appointment.booking,
    );
  }

  Future<SessionCommandOutcome> cancel(String workspaceId, {required String bookingId}) =>
      _run('cancel:$bookingId', (id) => _port.cancel(workspaceId, requestId: id, bookingId: bookingId));

  /// The place [bookingId] moved to [sessionId], another date of the same class: one intent per place and date.
  Future<SessionCommandOutcome> move(String workspaceId, {required String bookingId, required String sessionId}) => _run(
    'move:$bookingId:$sessionId',
    (id) => _port.move(workspaceId, requestId: id, bookingId: bookingId, sessionId: sessionId),
  );

  /// #3635 -- the person checks themselves in to their own [bookingId].
  Future<SessionCommandOutcome> checkIn(String workspaceId, {required String bookingId}) =>
      _run('in:$bookingId', (id) => _port.checkIn(workspaceId, requestId: id, bookingId: bookingId));

  Future<SessionCommandOutcome> _run(String intent, Future<SessionBookingAnswer> Function(String id) send) async {
    final again = _pending.containsKey(intent);
    final id = _pending[intent] ??= _newId();
    try {
      final answer = await send(id);
      _pending.remove(intent);
      return SessionCommandDone(answer);
    } on Object catch (e, st) {
      if (_isLost(e) || staysUnknown(e, earlier: again)) {
        // the request id stays: sent again, the server answers what it did the first time
        TraceLogger.instance.warn('sessions', 'a booking command lost its answer', error: e, stackTrace: st);
        return SessionCommandLost(e);
      }
      TraceLogger.instance.warn('sessions', 'a booking command was refused', error: e, stackTrace: st);
      _pending.remove(intent);
      return SessionCommandRefused(e);
    }
  }
}
