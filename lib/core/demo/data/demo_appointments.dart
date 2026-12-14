// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 (studio S8) -- the Demo's appointments, as 1176 keeps them: the free times of a service offered as an appointment
// are the hours of each practitioner who gives it (in a fixed order: by name, then id) less what their appointments
// occupy, buffers included, on the service's step, with a room of the kind it needs free for the same range, inside the
// booking window; one per start for anyone. Booking a free time makes a session of one in the Demo's book of classes
// and the person's booking in it; a time no longer free is refused with the next free times; the same request answers
// once.
import 'dart:convert' show jsonEncode;

import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/service_item.dart';
import '../../codes/dk_code.dart';
import '../../settings/setting_defaults.g.dart';
import '../demo_clock.dart' show demoAt, demoDateOf;
import '../seed/demo_session_seed.dart';
import 'demo_money.dart';
import 'demo_sessions.dart' show DemoSessionBooking;

/// How many next free times a refusal names (as 1176's session_next_free_times is asked for).
const _nextCount = 5;

/// Minutes before a session its booking closes (the default of `sessions.booking_closes_minutes`).
int get _closesMinutes => SettingDefaults.sessionsBookingClosesMinutes;

/// What an appointment occupies: its practitioner, its room (none online) and its range, buffers included.
typedef _Held = ({String practitionerId, String? room, DateTime from, DateTime to});

/// A free time with the practitioner's place in the fixed order and the rooms free for it.
typedef _Free = ({FreeTime time, int rank, List<String?> rooms});

class DemoAppointments implements AppointmentPort {
  DemoAppointments(this._money, this._book);

  final DemoMoney _money;
  final DemoSessionBooking _book;
  final List<_Held> _held = [];
  final Map<String, AppointmentAnswer> _answers = {};

  Future<ServiceItem?> _service(String workspaceId, String serviceId) async =>
      (await _money.commercialTerms.fetchServices(workspaceId))
          .where((s) => s.id == serviceId && _bookable(s))
          .firstOrNull;

  static bool _bookable(ServiceItem s) =>
      s.active && s.session.offeredAs == ServiceOffer.appointment && (s.durationMinutes ?? 0) > 0;

  List<SessionPractitioner> _givers(String workspaceId, String serviceId, String? practitionerId) => [
    for (final p in demoSessionPractitioners[workspaceId] ?? const <SessionPractitioner>[])
      if (!p.retired && p.serviceIds.contains(serviceId) && (practitionerId == null || p.id == practitionerId)) p,
  ]..sort((a, b) => switch (a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase())) {
      0 => a.id.compareTo(b.id),
      final c => c,
    });

  @override
  Future<List<AppointmentService>> services(String workspaceId) async => [
    for (final s in (await _money.commercialTerms.fetchServices(workspaceId)).where(_bookable).toList()
      ..sort((a, b) => a.name.compareTo(b.name)))
      AppointmentService(
        id: s.id,
        name: s.name,
        durationMinutes: s.durationMinutes!,
        practitioners: [
          for (final p in _givers(workspaceId, s.id, null))
            if (p.publicConsent) AppointmentPractitioner(id: p.id, name: p.displayName),
        ],
      ),
  ];

  /// Every free time of [service] on [day] for [practitionerId] or anyone, by start then the fixed order.
  List<_Free> _free(String workspaceId, ServiceItem service, String? practitionerId, DateTime day) {
    final times = service.session.appointment;
    final before = Duration(minutes: times.bufferBefore ?? SettingDefaults.sessionsAppointmentBufferBeforeMinutes);
    final after = Duration(minutes: times.bufferAfter ?? SettingDefaults.sessionsAppointmentBufferAfterMinutes);
    final step = times.step ?? SettingDefaults.sessionsAppointmentStepMinutes;
    final length = Duration(minutes: service.durationMinutes!);
    final now = _money.clock();
    final earliest = now.add(Duration(minutes: _closesMinutes));
    final latest = now.add(const Duration(days: SettingDefaults.sessionsBookingOpensDays));
    final kind = service.session.roomKind.trim().toLowerCase();
    final rooms = service.session.delivery == ServiceDelivery.online
        ? const <String?>[null]
        : [
            for (final r in (demoSessionRooms[workspaceId] ?? const <SessionRoom>[]).toList()
              ..sort((a, b) => a.name.compareTo(b.name)))
              if (!r.retired && (kind.isEmpty || r.kind.trim().toLowerCase() == kind)) r.name,
          ];
    bool clear(bool Function(_Held h) whose, DateTime from, DateTime to) =>
        !_held.any((h) => whose(h) && h.from.isBefore(to) && from.isBefore(h.to));
    DateTime at(int minute) => demoAt(day.year, day.month, day.day, minute ~/ 60, minute % 60);
    final out = <_Free>[];
    final givers = _givers(workspaceId, service.id, practitionerId);
    for (var rank = 0; rank < givers.length; rank++) {
      final p = givers[rank];
      for (final h in p.hours.where((h) => h.weekday == day.weekday)) {
        for (var m = h.startMinute; m + service.durationMinutes! <= h.endMinute; m += step) {
          final start = at(m);
          if (start.isBefore(earliest) || start.isAfter(latest)) continue;
          final from = start.subtract(before);
          final to = start.add(length + after);
          if (!clear((x) => x.practitionerId == p.id, from, to)) continue;
          final free = [for (final r in rooms) if (r == null || clear((x) => x.room == r, from, to)) r];
          if (free.isEmpty) continue;
          out.add((time: FreeTime(practitionerId: p.id, startsAt: start, endsAt: start.add(length)), rank: rank, rooms: free));
        }
      }
    }
    return out..sort((a, b) => switch (a.time.startsAt.compareTo(b.time.startsAt)) {
      0 => a.rank.compareTo(b.rank),
      final c => c,
    });
  }

  /// One free time per start: the first practitioner in the fixed order who has it.
  static List<FreeTime> _onePerStart(Iterable<_Free> all) {
    final seen = <DateTime>{};
    return [for (final f in all) if (seen.add(f.time.startsAt)) f.time];
  }

  @override
  Future<List<FreeTime>> freeTimes(
    String workspaceId, {
    required String serviceId,
    String? practitionerId,
    required DateTime day,
  }) async {
    final service = await _service(workspaceId, serviceId);
    return service == null ? const [] : _onePerStart(_free(workspaceId, service, practitionerId, day));
  }

  @override
  Future<AppointmentAnswer> book(
    String workspaceId, {
    required String requestId,
    required String serviceId,
    String? practitionerId,
    required DateTime startsAt,
    required String memberId,
  }) async {
    if (_answers[requestId] case final a?) return _replay(a);
    final service = await _service(workspaceId, serviceId);
    if (service == null) throw _refused({'reason': SessionBookingRefusal.notBookable.wire});
    final day = demoDateOf(startsAt);
    final pick = _free(workspaceId, service, practitionerId, day).where((f) => f.time.startsAt == startsAt).firstOrNull;
    if (pick == null) {
      throw _refused({'reason': SessionBookingRefusal.taken.wire, 'next': _next(workspaceId, service, practitionerId, startsAt)});
    }
    final room = pick.rooms.first;
    final session = BookableSession(
      id: 'demo-appointment-${_answers.length + 1}-${startsAt.millisecondsSinceEpoch}',
      serviceName: service.name,
      startsAt: pick.time.startsAt,
      endsAt: pick.time.endsAt,
      capacity: 1,
      roomName: room ?? '',
      practitionerId: pick.time.practitionerId,
      serviceId: service.id,
    );
    _book.put(session);
    final booking = await _book.book(workspaceId, requestId: requestId, sessionId: session.id, memberId: memberId);
    final times = service.session.appointment;
    _held.add((
      practitionerId: pick.time.practitionerId,
      room: room,
      from: pick.time.startsAt.subtract(
        Duration(minutes: times.bufferBefore ?? SettingDefaults.sessionsAppointmentBufferBeforeMinutes),
      ),
      to: pick.time.endsAt.add(Duration(minutes: times.bufferAfter ?? SettingDefaults.sessionsAppointmentBufferAfterMinutes)),
    ));
    return _answers[requestId] = AppointmentAnswer(
      booking: booking,
      sessionId: session.id,
      practitionerId: pick.time.practitionerId,
      startsAt: pick.time.startsAt,
      endsAt: pick.time.endsAt,
    );
  }

  /// The next free times after [after], from its day on over the booking window, as a refusal names them.
  List<Map<String, String>> _next(String workspaceId, ServiceItem service, String? practitionerId, DateTime after) {
    final out = <FreeTime>[];
    final first = demoDateOf(after);
    for (var d = 0; d <= SettingDefaults.sessionsBookingOpensDays && out.length < _nextCount; d++) {
      final day = DateTime(first.year, first.month, first.day + d);
      out.addAll(_onePerStart(_free(workspaceId, service, practitionerId, day)).where((f) => f.startsAt.isAfter(after)));
    }
    return [
      for (final f in out.take(_nextCount))
        {
          'practitioner_id': f.practitionerId,
          'starts_at': f.startsAt.toUtc().toIso8601String(),
          'ends_at': f.endsAt.toUtc().toIso8601String(),
        },
    ];
  }

  static AppointmentAnswer _replay(AppointmentAnswer a) => AppointmentAnswer(
    booking: SessionBookingAnswer(bookingId: a.booking.bookingId, state: a.booking.state, replayed: true),
    sessionId: a.sessionId,
    practitionerId: a.practitionerId,
    startsAt: a.startsAt,
    endsAt: a.endsAt,
  );

  static PostgrestException _refused(Map<String, Object> detail) =>
      PostgrestException(message: 'refused', code: DkCode.dko08, details: jsonEncode(detail));
}
