// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sessions waiting for their engagement, kept in memory (the Demo's, and the tests'), under the server's rules: a
// session takes the one engagement in force on its day that covers its service, waits when two or more could be chosen,
// when its engagement has ended by its day or when none covers it; a choice names an engagement in force for that session,
// is made over the revision the session was read at, and a completed session keeps the one it has. The engagements are
// read from the practitioners' own store, so ending one in the practitioner's sheet lists its sessions here.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/practitioner_engagements.dart';
import '../domain/session_engagement_choice.dart';

/// A session as this store keeps it: what decides its engagement, and the one it has.
class HeldSession {
  HeldSession({
    required this.id,
    required this.practitionerId,
    required this.practitionerName,
    required this.serviceId,
    required this.serviceName,
    required this.startsAt,
    this.completed = false,
    this.engagementId,
  });

  final String id;
  final String practitionerId;
  final String practitionerName;
  final String serviceId;
  final String serviceName;
  final DateTime startsAt;
  final bool completed;
  String? engagementId;
  int revision = 1;
}

class InMemorySessionEngagements implements SessionEngagementPort {
  /// The sessions of each business, given their engagement as the server gives it when they are written.
  InMemorySessionEngagements({
    required this.engagements,
    Map<String, List<HeldSession>> sessions = const {},
    required this.now,
  }) : _sessions = {
         for (final e in sessions.entries) e.key: [...e.value],
       };

  /// Where the practitioners' engagements are kept.
  final PractitionerEngagementReader engagements;

  /// The clock "still to come" is read against.
  final DateTime Function() now;

  final Map<String, List<HeldSession>> _sessions;

  /// The seeded sessions given their engagement, once, before anything is read or chosen.
  late final Future<void> _ready = Future.wait([
    for (final e in _sessions.entries)
      for (final s in e.value) _taken(e.key, s),
  ]);

  static PostgrestException _refused(
    String code,
    String detail,
    String message,
  ) => PostgrestException(message: message, code: code, details: detail);

  Future<List<PractitionerEngagement>> _inForce(
    String workspaceId,
    HeldSession s,
  ) async => engagementsInForce(
    await engagements.engagements(workspaceId, s.practitionerId),
    serviceId: s.serviceId,
    day: s.startsAt,
  );

  /// Gives [s] the only engagement in force, as the server does when the session is written.
  Future<void> _taken(String workspaceId, HeldSession s) async {
    if (s.engagementId != null) return;
    final inForce = await _inForce(workspaceId, s);
    if (inForce.length == 1) s.engagementId = inForce.single.id;
  }

  @override
  Future<List<SessionEngagementWaiting>> waiting(String workspaceId) async {
    await _ready;
    final at = now();
    final out = <SessionEngagementWaiting>[];
    for (final s in _sessions[workspaceId] ?? const <HeldSession>[]) {
      if (s.completed || !s.startsAt.isAfter(at)) continue;
      final held = await engagements.engagements(workspaceId, s.practitionerId);
      if (!held.any((e) => e.kind.stated)) continue;
      final inForce = engagementsInForce(
        held,
        serviceId: s.serviceId,
        day: s.startsAt,
      );
      final ids = {for (final e in inForce) e.id};
      final waits = s.engagementId == null
          ? inForce.length != 1
          : !ids.contains(s.engagementId);
      if (!waits) continue;
      out.add(
        SessionEngagementWaiting(
          sessionId: s.id,
          revision: s.revision,
          startsAt: s.startsAt,
          serviceName: s.serviceName,
          practitionerName: s.practitionerName,
          engagementKind: s.engagementId == null
              ? null
              : held.where((e) => e.id == s.engagementId).firstOrNull?.kind,
          choices: [
            for (final e in inForce)
              EngagementChoice(
                id: e.id,
                kind: e.kind,
                validFrom: e.validFrom,
                validUntil: e.validUntil,
              ),
          ],
        ),
      );
    }
    return out..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  @override
  Future<void> choose(
    String workspaceId,
    String sessionId,
    String engagementId, {
    required int expectedRevision,
  }) async {
    await _ready;
    final s = (_sessions[workspaceId] ?? const <HeldSession>[])
        .where((x) => x.id == sessionId)
        .firstOrNull;
    if (s == null) {
      throw _refused(
        DkCode.dko01,
        'session_unknown',
        'not a session of this business',
      );
    }
    if (s.revision != expectedRevision) {
      throw _refused(
        DkCode.dko05,
        'session_changed',
        'the session changed since it was read',
      );
    }
    if (s.completed && s.engagementId != engagementId) {
      throw _refused(
        DkCode.dko01,
        'engagement_frozen',
        'a completed session keeps the engagement it was given under',
      );
    }
    if (!(await _inForce(workspaceId, s)).any((e) => e.id == engagementId)) {
      throw _refused(
        DkCode.dko01,
        'engagement_not_in_force',
        "This engagement has ended or is not this practitioner's",
      );
    }
    s
      ..engagementId = engagementId
      ..revision += 1;
  }

  /// The engagement [sessionId] is given under, or null.
  Future<String?> engagementOf(String workspaceId, String sessionId) async {
    await _ready;
    return (_sessions[workspaceId] ?? const <HeldSession>[])
        .where((x) => x.id == sessionId)
        .firstOrNull
        ?.engagementId;
  }
}
