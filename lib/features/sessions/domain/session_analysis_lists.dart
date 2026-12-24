// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two lists behind the figures on classes: the classes of the coming days with their places, and the running passes
// that end soon. The server decides what belongs in each and sends the numbers it decided by. Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// One class of the coming days.
@immutable
class ClassAhead {
  const ClassAhead({
    required this.sessionId,
    required this.service,
    required this.startsAt,
    required this.taken,
    required this.places,
  });

  /// Reads one entry of `classes`.
  factory ClassAhead.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'class_places_ahead_v1.classes');
    return ClassAhead(
      sessionId: r.string('session_id'),
      service: r.stringOr('service'),
      startsAt: r.dateTime('starts_at'),
      taken: r.integer('taken'),
      places: r.integer('places'),
    );
  }

  final String sessionId;
  final String service;

  /// The instant it starts.
  final DateTime startsAt;
  final int taken;
  final int places;
}

/// The classes of the next [days] days, today included, the earliest first.
@immutable
class ClassesAhead {
  const ClassesAhead({required this.days, required this.classes});

  /// Reads the server's answer.
  factory ClassesAhead.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'class_places_ahead_v1');
    return ClassesAhead(
      days: r.integer('days'),
      classes: [for (final c in r.list('classes')) ClassAhead.fromJson(c)],
    );
  }

  final int days;
  final List<ClassAhead> classes;
}

/// One running pass with few classes or few days left.
@immutable
class PassEnding {
  const PassEnding({
    required this.entitlementId,
    required this.memberId,
    required this.name,
    required this.pass,
    this.sessionsLeft,
    this.validUntil,
  });

  /// Reads one entry of `passes`.
  factory PassEnding.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'passes_ending_v1.passes');
    return PassEnding(
      entitlementId: r.string('entitlement_id'),
      memberId: r.string('member_id'),
      name: r.stringOr('name'),
      pass: r.stringOr('pass'),
      sessionsLeft: r.intOrNull('sessions_left'),
      validUntil: switch (r.stringOrNull('valid_until')) {
        final day? => DateTime.tryParse(day),
        null => null,
      },
    );
  }

  final String entitlementId;
  final String memberId;
  final String name;

  /// The pass, as it was sold.
  final String pass;

  /// Null for a pass that is not counted in classes.
  final int? sessionsLeft;

  /// The last day it can be used; null when it has none.
  final DateTime? validUntil;
}

/// The passes with at most [maxSessions] classes or [maxDays] days left.
@immutable
class PassesEnding {
  const PassesEnding({required this.maxSessions, required this.maxDays, required this.passes});

  /// Reads the server's answer.
  factory PassesEnding.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'passes_ending_v1');
    return PassesEnding(
      maxSessions: r.integer('max_sessions'),
      maxDays: r.integer('max_days'),
      passes: [for (final p in r.list('passes')) PassEnding.fromJson(p)],
    );
  }

  final int maxSessions;
  final int maxDays;
  final List<PassEnding> passes;
}

/// Where the two lists are read: the server, or the Demo. Each is refused without the right its figure asks for.
abstract interface class SessionAnalysisPort {
  /// The classes of the coming days of [workspaceId].
  Future<ClassesAhead> classesAhead(String workspaceId);

  /// The passes of [workspaceId] that end soon.
  Future<PassesEnding> passesEnding(String workspaceId);
}
