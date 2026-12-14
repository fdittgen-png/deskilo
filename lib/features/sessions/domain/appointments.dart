// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 (studio S8) -- an appointment: a service offered as one, a practitioner or anyone, a day and one of the free times
// the server computes (1176), and the answer of booking it. The server decides every free time and every rule: nothing
// here judges one. A refused time carries the next free times the server offers instead.
import 'dart:convert' show jsonDecode;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import '../../../core/trace/trace_logger.dart';
import 'session_booking.dart';

/// A practitioner the picker may name: one who agreed to be shown (1103). The others are reached through "anyone".
@immutable
class AppointmentPractitioner {
  const AppointmentPractitioner({required this.id, required this.name});

  final String id;
  final String name;
}

/// A service booked as an appointment, with the practitioners the picker names for it.
@immutable
class AppointmentService {
  const AppointmentService({
    required this.id,
    required this.name,
    required this.durationMinutes,
    this.practitioners = const [],
  });

  final String id;
  final String name;
  final int durationMinutes;
  final List<AppointmentPractitioner> practitioners;
}

/// One free time: when it starts and ends, and the practitioner who has it.
@immutable
class FreeTime {
  const FreeTime({required this.practitionerId, required this.startsAt, required this.endsAt});

  factory FreeTime.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'free_time');
    return FreeTime(
      practitionerId: r.stringOr('practitioner_id'),
      startsAt: r.dateTime('starts_at'),
      endsAt: r.dateTime('ends_at'),
    );
  }

  final String practitionerId;
  final DateTime startsAt;
  final DateTime endsAt;

  @override
  bool operator ==(Object other) =>
      other is FreeTime && other.practitionerId == practitionerId && other.startsAt == startsAt && other.endsAt == endsAt;

  @override
  int get hashCode => Object.hash(practitionerId, startsAt, endsAt);
}

/// The next free times a refusal of a time that is no longer free names (`next` in its detail); empty for any other
/// refusal or a detail that names none.
List<FreeTime> nextFreeTimesOf(Object? details) {
  final map = switch (details) {
    final Map<Object?, Object?> m => m,
    final String text when text.trimLeft().startsWith('{') => _decode(text),
    _ => null,
  };
  final next = map?[_nextKey];
  if (next is! List) return const [];
  return [for (final n in next) FreeTime.fromJson(n)];
}

Map<Object?, Object?>? _decode(String text) {
  try {
    final decoded = jsonDecode(text);
    return decoded is Map<Object?, Object?> ? decoded : null;
  } on Object catch (e, st) {
    // a detail that is not JSON names no next free time
    TraceLogger.instance.log(TraceLevel.debug, 'sessions', 'a refusal detail was not read', error: e, stackTrace: st);
    return null;
  }
}

const _nextKey = 'next';

/// The server's answer to booking an appointment: the booking (S3's answer) and the session made for it.
@immutable
class AppointmentAnswer {
  const AppointmentAnswer({
    required this.booking,
    required this.sessionId,
    required this.practitionerId,
    required this.startsAt,
    required this.endsAt,
  });

  factory AppointmentAnswer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'appointment_answer');
    return AppointmentAnswer(
      booking: SessionBookingAnswer.fromJson(json),
      sessionId: r.string('session_id'),
      practitionerId: r.stringOr('practitioner_id'),
      startsAt: r.dateTime('starts_at'),
      endsAt: r.dateTime('ends_at'),
    );
  }

  final SessionBookingAnswer booking;
  final String sessionId;
  final String practitionerId;
  final DateTime startsAt;
  final DateTime endsAt;
}

/// Where appointments are read and booked: the server, or the Demo.
abstract interface class AppointmentPort {
  /// The services of [workspaceId] booked as appointments, by name, each with the practitioners who agreed to be named.
  Future<List<AppointmentService>> services(String workspaceId);

  /// The free times of [serviceId] on [day] (the business's calendar day), for [practitionerId] or, null, anyone: one
  /// per start, by start.
  Future<List<FreeTime>> freeTimes(
    String workspaceId, {
    required String serviceId,
    String? practitionerId,
    required DateTime day,
  });

  /// Books the free time starting at [startsAt] for [memberId], with [practitionerId] or, null, anyone.
  Future<AppointmentAnswer> book(
    String workspaceId, {
    required String requestId,
    required String serviceId,
    String? practitionerId,
    required DateTime startsAt,
    required String memberId,
  });

  /// Moves the appointment [bookingId] to the free time starting at [startsAt] with [practitionerId] or, null, anyone,
  /// while its free cancellation lasts; its deposit and its price follow it (1191).
  Future<AppointmentAnswer> reschedule(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    String? practitionerId,
    required DateTime startsAt,
  });
}
