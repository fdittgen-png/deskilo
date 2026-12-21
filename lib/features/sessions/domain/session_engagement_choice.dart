// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The engagement a session is given under. The server gives a session the one engagement of its practitioner in force on
// its day that covers its service; with two or more it guesses nothing, and the session waits for the person assigning to
// choose. A session also waits when its engagement has ended by its day, or when none covers it. A completed session keeps
// the engagement it had. This file holds what such a waiting session is, the rule that finds the engagements it may take,
// and the port the page reads and chooses through.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'practitioner_engagements.dart';

/// One engagement a waiting session may take: its id, its word and its dates. Never its supplier or member: the list is
/// read by whoever reads the practitioners, an assistant included.
@immutable
class EngagementChoice {
  const EngagementChoice({
    required this.id,
    required this.kind,
    this.validFrom,
    this.validUntil,
  });

  factory EngagementChoice.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'session engagement choice');
    return EngagementChoice(
      id: r.string('id'),
      kind: EngagementKind.of(r.stringOrNull('kind')),
      validFrom: _day(r.stringOrNull('valid_from')),
      validUntil: _day(r.stringOrNull('valid_until')),
    );
  }

  final String id;
  final EngagementKind kind;
  final DateTime? validFrom;
  final DateTime? validUntil;
}

/// A session still to come whose engagement is to be chosen: [engagementKind] is the word of the one it has (ended by its
/// day), or null when it has none; [choices] the engagements it may take, possibly none.
@immutable
class SessionEngagementWaiting {
  const SessionEngagementWaiting({
    required this.sessionId,
    required this.revision,
    required this.startsAt,
    required this.serviceName,
    required this.practitionerName,
    this.engagementKind,
    this.choices = const [],
  });

  factory SessionEngagementWaiting.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'session engagement waiting');
    final held = r.stringOrNull('engagement_kind');
    return SessionEngagementWaiting(
      sessionId: r.string('session_id'),
      revision: r.integer('revision'),
      startsAt: r.dateTime('starts_at'),
      serviceName: r.string('service_name'),
      practitionerName: r.string('practitioner_name'),
      engagementKind: held == null ? null : EngagementKind.of(held),
      choices: r.objects('choices', (c) => EngagementChoice.fromJson(c.json)),
    );
  }

  final String sessionId;

  /// The revision the session was read at: the choice is saved over it.
  final int revision;
  final DateTime startsAt;
  final String serviceName;
  final String practitionerName;
  final EngagementKind? engagementKind;
  final List<EngagementChoice> choices;

  /// Why it waits: it had an engagement that has ended by its day, two or more may be chosen, or none covers it.
  SessionEngagementWait get why => engagementKind != null
      ? SessionEngagementWait.ended
      : choices.isEmpty
      ? SessionEngagementWait.noneCovers
      : SessionEngagementWait.choose;
}

/// Why a session waits for its engagement.
enum SessionEngagementWait { ended, choose, noneCovers }

/// The engagements of [held] (one practitioner's) a session of [serviceId] on [day] may take, as the server finds them:
/// the stated ones in force that cover the service, or "not stated" when none of them does.
List<PractitionerEngagement> engagementsInForce(
  List<PractitionerEngagement> held, {
  required String serviceId,
  required DateTime day,
}) {
  final covering = [
    for (final e in held)
      if (e.runsOn(day) && e.covers(serviceId)) e,
  ];
  final stated = [
    for (final e in covering)
      if (e.kind.stated) e,
  ];
  return stated.isNotEmpty
      ? stated
      : [
          for (final e in covering)
            if (e.kind == EngagementKind.unstated) e,
        ];
}

/// The port the page reads the waiting sessions and chooses through. A refusal is the server's: DKO01 an engagement ended
/// or of another practitioner, or a completed session; DKO05 the session changed since it was read; DKN01 no right.
abstract interface class SessionEngagementPort {
  /// The sessions of [workspaceId] still to come that wait for their engagement, by their start.
  Future<List<SessionEngagementWaiting>> waiting(String workspaceId);

  /// Gives [sessionId] the engagement [engagementId], over the revision it was read at.
  Future<void> choose(
    String workspaceId,
    String sessionId,
    String engagementId, {
    required int expectedRevision,
  });
}

DateTime? _day(String? iso) {
  if (iso == null) return null;
  final d = DateTime.parse(iso);
  return DateTime(d.year, d.month, d.day);
}
