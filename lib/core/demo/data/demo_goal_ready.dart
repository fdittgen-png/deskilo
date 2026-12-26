// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the first goal of a demo space can be done, read from what the space
// holds, with the pieces the server names (`setup_goal_ready`) in its order.
import '../../../features/money/domain/service_session_facts.dart';
import '../../../features/sessions/domain/session_resources.dart';
import '../../../features/sessions/domain/session_timetable.dart';
import '../../../features/workspace/domain/member.dart';
import '../../../features/workspace/domain/setup_status.dart';
import '../seed/demo_session_seed.dart';
import 'demo_money.dart';

/// What [demoGoalAnswer] reads of the space [id]: its [money], its active
/// [members], and the steps of its guide that are [ready].
typedef DemoGoalFacts = ({String id, DemoMoney money, List<Member> members, Set<String> ready, bool asksVat});

/// Whether [goal] can be done in the space of [facts], or the piece it lacks.
SetupGoalAnswer demoGoalAnswer(SetupGoal goal, DemoGoalFacts facts) {
  final lacks = switch (goal) {
    SetupGoal.classBooking => _classLacks(facts),
    SetupGoal.appointment => _appointmentLacks(facts),
    SetupGoal.placeBooking => _firstOf([
      (SetupGoalPiece.noPlace, !facts.ready.contains('places')),
      (SetupGoalPiece.noOpenDay, !facts.ready.contains('hours')),
      (SetupGoalPiece.noPrice, !facts.ready.contains('pricing')),
    ]),
    SetupGoal.membershipFee => _feeLacks(facts),
    SetupGoal.invoice => _firstOf([
      (SetupGoalPiece.noIdentity, !facts.ready.contains('legal_identity')),
      (SetupGoalPiece.noVat, facts.asksVat && !facts.ready.contains('vat')),
      (SetupGoalPiece.noCustomer, !facts.members.any((m) => !m.isOwner)),
    ]),
  };
  return lacks == null ? const SetupGoalCan() : SetupGoalLacks(lacks);
}

/// The first piece of [checks] that is missing; null when none is.
SetupGoalPiece? _firstOf(List<(SetupGoalPiece, bool)> checks) {
  for (final (piece, missing) in checks) {
    if (missing) return piece;
  }
  return null;
}

/// What the class lacks that comes furthest, as the server picks it. A class
/// repeats every week, so one with places has a coming date with a free one.
SetupGoalPiece? _classLacks(DemoGoalFacts facts) {
  final teachers = {
    for (final p in demoSessionPractitioners[facts.id] ?? const <SessionPractitioner>[])
      if (!p.retired) p.id,
  };
  final rooms = {
    for (final r in demoSessionRooms[facts.id] ?? const <SessionRoom>[])
      if (!r.retired) r.id,
  };
  final online = {
    for (final s in facts.money.services)
      if (s.session.delivery == ServiceDelivery.online) s.id,
  };
  const order = [SetupGoalPiece.noClass, SetupGoalPiece.classFull, SetupGoalPiece.noTeacher, SetupGoalPiece.noRoom];
  var best = 0;
  for (final entry in demoSessionTimetable(facts.money.clock())[facts.id] ?? const <TimetableEntry>[]) {
    if (entry.retired) continue;
    final lacks = _firstOf([
      (SetupGoalPiece.classFull, entry.capacity < 1),
      (SetupGoalPiece.noTeacher, !teachers.contains(entry.practitionerId)),
      (SetupGoalPiece.noRoom, !online.contains(entry.serviceId) && !rooms.contains(entry.roomId)),
    ]);
    if (lacks == null) return null;
    if (order.indexOf(lacks) > best) best = order.indexOf(lacks);
  }
  return order[best];
}

/// What stands between a client and an appointment. Hours are weekly, so who
/// has some has a free time in one of the coming weeks.
SetupGoalPiece? _appointmentLacks(DemoGoalFacts facts) {
  final offered = {
    for (final s in facts.money.services)
      if (s.workspaceId == facts.id && s.active && s.session.offeredAs == ServiceOffer.appointment) s.id,
  };
  final givers = [
    for (final p in demoSessionPractitioners[facts.id] ?? const <SessionPractitioner>[])
      if (!p.retired && p.serviceIds.any(offered.contains)) p,
  ];
  return _firstOf([
    (SetupGoalPiece.noService, offered.isEmpty),
    (SetupGoalPiece.nobodyOffers, givers.isEmpty),
    (SetupGoalPiece.noHours, givers.every((p) => p.hours.isEmpty)),
  ]);
}

/// A membership with a fee, and somebody besides the owner who is on it.
SetupGoalPiece? _feeLacks(DemoGoalFacts facts) {
  final bands = [
    for (final b in facts.money.feeBands)
      if (b.workspaceId == facts.id && b.feeCents > 0) b,
  ];
  return _firstOf([
    (SetupGoalPiece.noFee, bands.isEmpty),
    (
      SetupGoalPiece.nobodyOnFee,
      !facts.members.any(
        (m) => !m.isOwner && bands.any((b) => b.fromPct <= m.subscriptionPct && m.subscriptionPct <= b.toPct),
      ),
    ),
  ]);
}
