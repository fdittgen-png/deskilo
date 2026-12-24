// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lists behind the figures on classes in the Demo, by the server's rules, from what the Demo already holds: its
// bookable classes (`class_places_ahead_v1`) and what each customer holds (`passes_ending_v1`).
import 'package:timezone/timezone.dart' as tz;

import '../../time/workspace_calendar.dart' show workspaceLocationOf;
import '../seed/demo_course_features.dart';

/// The server's numbers: how many days are coming, and when a pass is ending.
const _daysAhead = 7;
const _maxSessions = 2;
const _maxDays = 14;

/// The two lists of a Demo business.
class DemoSessionAnalysis implements SessionAnalysisPort {
  DemoSessionAnalysis({required this.booking, required this.customers, required this.now, required this.zoneOf});

  final SessionBookingPort booking;
  final DeskCustomersPort customers;

  /// The Demo's clock.
  final DateTime Function() now;

  /// The time zone of a business by its id: its days are read on its own calendar.
  final String Function(String workspaceId) zoneOf;

  /// The instant the day [offset] days after today begins in the business.
  DateTime _dayStart(String workspaceId, int offset) {
    final zone = workspaceLocationOf(zoneOf(workspaceId));
    final today = tz.TZDateTime.from(now(), zone);
    return tz.TZDateTime(zone, today.year, today.month, today.day + offset);
  }

  @override
  Future<ClassesAhead> classesAhead(String workspaceId) async => ClassesAhead(
    days: _daysAhead,
    classes: [
      for (final s in await booking.upcoming(
        workspaceId,
        from: _dayStart(workspaceId, 0),
        to: _dayStart(workspaceId, _daysAhead),
      ))
        // an appointment is one person's own time: it has no places to fill
        if (!s.appointment)
          ClassAhead(
            sessionId: s.id,
            service: s.serviceName,
            startsAt: s.startsAt,
            taken: s.taken,
            places: s.capacity,
          ),
    ],
  );

  @override
  Future<PassesEnding> passesEnding(String workspaceId) async {
    final start = _dayStart(workspaceId, 0);
    final today = DateTime.utc(start.year, start.month, start.day);
    bool ending(DeskHolding h) {
      if (h.kind != SessionProductKind.sessionPass || h.pending || h.frozenUntil != null) return false;
      final left = h.sessionsLeft;
      final days = switch (h.validUntil) {
        final d? => DateTime.utc(d.year, d.month, d.day).difference(today).inDays,
        null => null,
      };
      if ((left != null && left <= 0) || (days != null && days < 0)) return false;
      return (left != null && left <= _maxSessions) || (days != null && days <= _maxDays);
    }

    final all = (await customers.read(workspaceId)).customers;
    return PassesEnding(
      maxSessions: _maxSessions,
      maxDays: _maxDays,
      passes: [
        for (final c in all)
          for (final h in c.holdings ?? const <DeskHolding>[])
            if (ending(h))
              PassEnding(
                entitlementId: h.entitlementId ?? '${c.memberId}-${h.name}',
                memberId: c.memberId,
                name: c.name,
                pass: h.name,
                sessionsLeft: h.sessionsLeft,
                validUntil: h.validUntil,
              ),
      ],
    );
  }

  /// How many appointments start today and on the days after it, and how many days that is.
  Future<({int count, int days})> appointmentsAhead(String workspaceId) async {
    final ahead = await booking.upcoming(
      workspaceId,
      from: _dayStart(workspaceId, 0),
      to: _dayStart(workspaceId, _daysAhead),
    );
    return (count: ahead.where((s) => s.appointment).length, days: _daysAhead);
  }

  /// Whether [at] is on today's date of the business.
  bool isToday(String workspaceId, DateTime at) =>
      !at.isBefore(_dayStart(workspaceId, 0)) && at.isBefore(_dayStart(workspaceId, 1));

  /// The ids of the members of [workspaceId] with a running membership.
  Future<Set<String>> membershipHolders(String workspaceId) async => {
    for (final c in (await customers.read(workspaceId)).customers)
      for (final h in c.holdings ?? const <DeskHolding>[])
        if (h.kind == SessionProductKind.membership && !h.pending && h.frozenUntil == null) c.memberId,
  };
}
