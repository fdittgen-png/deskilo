// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who leads a class: teachers and organisers in their order, the first a teacher and the lead. This file reads and writes
// them as the server does, holds what a person does with the list, and judges a list with the server's own reasons, so the
// form says beforehand what the server would refuse.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'session_leader_refusal.dart';
import 'session_resources.dart' show SessionPractitioner;

/// What somebody does in a class they lead.
enum LeaderRole {
  teacher('teacher'),
  organiser('organiser');

  const LeaderRole(this.wire);

  /// The role as the server writes it.
  final String wire;

  /// A role this app does not know reads as organiser: it grants nothing a teacher has.
  static LeaderRole of(String? wire) => wire == teacher.wire ? teacher : organiser;
}

/// One person who leads a class.
@immutable
class SessionLeader {
  const SessionLeader(this.practitionerId, {this.role = LeaderRole.teacher, this.name = ''});

  final String practitionerId;
  final LeaderRole role;

  /// The name the server gave beside the person; empty when it was read without one.
  final String name;

  bool get teaches => role == LeaderRole.teacher;

  /// The same person as [role].
  SessionLeader as(LeaderRole role) => SessionLeader(practitionerId, role: role, name: name);

  /// One element of a command's `leaders`.
  Map<String, Object?> toPayload() => {'practitioner_id': practitionerId, 'role': role.wire};

  /// The name is how the person is shown, not who leads: it does not make two leaders differ.
  @override
  bool operator ==(Object other) =>
      other is SessionLeader && other.practitionerId == practitionerId && other.role == role;

  @override
  int get hashCode => Object.hash(practitionerId, role);
}

/// The leaders an answer or a draft holds under `leaders`; empty when it has none, as an older server answers.
List<SessionLeader> sessionLeadersOf(JsonReader r) => [
  for (final l in r.listOrAbsent('leaders').map((l) => JsonReader.of(l, context: 'leaders')))
    SessionLeader(l.string('practitioner_id'), role: LeaderRole.of(l.stringOrNull('role')), name: l.stringOr('name')),
];

/// The leaders of an answer that names the [lead] beside them: a list without that name, as it answers a member where the
/// lead did not agree to be shown to everybody, gets it at its head. Empty where the answer holds no other leader.
List<SessionLeader> sessionLeadersWithLead(JsonReader r, String lead) {
  final leaders = sessionLeadersOf(r);
  if (leaders.isEmpty || lead.isEmpty || leaders.any((l) => l.name == lead)) return leaders;
  return [SessionLeader('', name: lead), ...leaders];
}

/// The names a page shows for a class read with names: its [leaders] in their order, or the [lead] alone where the answer
/// held none. Nobody is named by an empty name.
List<String> leaderNamesOf(List<SessionLeader> leaders, {required String lead}) =>
    [for (final name in leaders.isEmpty ? [lead] : leaders.map((l) => l.name)) if (name.isNotEmpty) name];

/// The names of a class read with ids alone, by the [names] the reader may see: of its [leaders] in their order, or of
/// [practitionerId] where they were not read. Whoever has no name there is left out.
List<String> leaderNamesBy(Map<String, String> names, List<SessionLeader> leaders, {required String practitionerId}) => [
  for (final id in leaders.isEmpty ? [practitionerId] : leaders.map((l) => l.practitionerId))
    if (names[id] case final name? when name.isNotEmpty) name,
];

/// Whether two lists name the same people in the same roles and order.
bool sameLeaders(List<SessionLeader> a, List<SessionLeader> b) =>
    a.length == b.length && a.indexed.every((l) => l.$2 == b[l.$1]);

/// What a person does with the leaders of a class. Each answers a new list; the first of it always is a teacher when
/// somebody of it teaches.
extension SessionLeaderList on List<SessionLeader> {
  /// Who leads the class: the first; null for an empty list.
  String? get leadId => firstOrNull?.practitionerId;

  /// The list with [leader] behind the others.
  List<SessionLeader> adding(SessionLeader leader) => _led([...this, leader]);

  /// The list without [practitionerId]; the first teacher behind a lead who leaves takes the lead.
  List<SessionLeader> without(String practitionerId) =>
      _led([for (final l in this) if (l.practitionerId != practitionerId) l]);

  /// The list with [practitionerId] as [role].
  List<SessionLeader> withRole(String practitionerId, LeaderRole role) =>
      _led([for (final l in this) if (l.practitionerId == practitionerId) l.as(role) else l]);

  /// Whether the person at [index] may change places with the one [by] places further.
  bool canMove(int index, int by) {
    final to = index + by;
    if (index < 0 || index >= length || to < 0 || to >= length) return false;
    // whoever comes to the head teaches
    return (index != 0 || this[to].teaches) && (to != 0 || this[index].teaches);
  }

  /// The list with the person at [index] [by] places further; the same list where that is not possible.
  List<SessionLeader> moving(int index, int by) {
    if (!canMove(index, by)) return this;
    final next = [...this];
    next.insert(index + by, next.removeAt(index));
    return next;
  }

  /// The list with [lead] at its head in the place of who led it: what a change that names one practitioner alone means.
  List<SessionLeader> ledBy(String lead) => leadId == lead
      ? this
      : [SessionLeader(lead), for (final l in skip(1)) if (l.practitionerId != lead) l];

  /// The list when the class becomes one of [serviceId]: a teacher among [practitioners] who does not give that one
  /// leaves, the organisers stay.
  List<SessionLeader> forService(String serviceId, Iterable<SessionPractitioner> practitioners) {
    final others = {for (final p in practitioners) if (!p.serviceIds.contains(serviceId)) p.id};
    return _led([for (final l in this) if (!l.teaches || !others.contains(l.practitionerId)) l]);
  }

  static List<SessionLeader> _led(List<SessionLeader> all) {
    final lead = all.indexWhere((l) => l.teaches);
    return lead <= 0 ? all : [all[lead], ...all.take(lead), ...all.skip(lead + 1)];
  }
}

/// Why the server would refuse [leaders] for [serviceId], asked in its order; null when it takes them. [practitioners] are
/// those of the business; [max] the most leaders there may be. An empty list has no lead.
SessionLeaderRefusal? sessionLeadersRefusal(
  List<SessionLeader> leaders, {
  required Iterable<SessionPractitioner> practitioners,
  required String serviceId,
  required int max,
  String? lead,
}) {
  if (leaders.isEmpty || !leaders.first.teaches) {
    return const SessionLeaderRefusal(SessionLeaderRefusalReason.leadNotTeacher);
  }
  if (lead != null && leaders.leadId != lead) return const SessionLeaderRefusal(SessionLeaderRefusalReason.leadDiffers);
  if ({for (final l in leaders) l.practitionerId}.length < leaders.length) {
    return const SessionLeaderRefusal(SessionLeaderRefusalReason.twice);
  }
  if (leaders.length > max) return SessionLeaderRefusal(SessionLeaderRefusalReason.tooMany, max);
  final active = {for (final p in practitioners) if (!p.retired) p.id: p.serviceIds};
  if (leaders.any((l) => !active.containsKey(l.practitionerId))) {
    return const SessionLeaderRefusal(SessionLeaderRefusalReason.notActive);
  }
  if (leaders.any((l) => l.teaches && !active[l.practitionerId]!.contains(serviceId))) {
    return const SessionLeaderRefusal(SessionLeaderRefusalReason.service);
  }
  return null;
}

/// What one date has of its own beside its time and room. A change that carries it states both: null gives the date what the
/// timetable says again. A change without it leaves the date's as they are.
@immutable
class DateOwn {
  const DateOwn({this.leaders, this.capacity});

  /// What the change of one date holds; null when it names neither.
  static DateOwn? of(JsonReader change) => change.json.containsKey('leaders') || change.json.containsKey('capacity')
      ? DateOwn(
          leaders: change.raw('leaders') == null ? null : sessionLeadersOf(change),
          capacity: change.intOrNull('capacity'),
        )
      : null;

  final List<SessionLeader>? leaders;
  final int? capacity;

  /// The keys of session_exception_save's p_change.
  Map<String, Object?> toPayload() => {
    'leaders': leaders?.map((l) => l.toPayload()).toList(),
    'capacity': capacity,
  };
}

/// Who leads an entry of the timetable, and one date of it (session_entry_leaders_v1).
@immutable
class EntryLeaders {
  const EntryLeaders({required this.leaders, required this.capacity, required this.maxLeaders, this.date});

  factory EntryLeaders.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_entry_leaders_v1');
    return EntryLeaders(
      leaders: sessionLeadersOf(r),
      capacity: r.integer('capacity'),
      maxLeaders: r.intOrNull('max_leaders') ?? 1,
      date: switch (r.objectOrNull('date')) {
        null => null,
        final d => DateLeaders.fromJson(d),
      },
    );
  }

  /// What a server that knows one practitioner only means: the lead alone, and nobody to add.
  EntryLeaders.leadAlone(String practitionerId, {required this.capacity})
    : leaders = [SessionLeader(practitionerId)],
      maxLeaders = 1,
      date = null;

  final List<SessionLeader> leaders;
  final int capacity;

  /// The most people who may lead one class here.
  final int maxLeaders;

  /// The date asked for; null when none was.
  final DateLeaders? date;
}

/// One date of an entry: who leads it and its places, whether the date says so itself, and how many places are booked.
@immutable
class DateLeaders {
  const DateLeaders({
    required this.leaders,
    required this.capacity,
    this.kind,
    this.ownLeaders = false,
    this.ownCapacity = false,
    this.booked = 0,
  });

  factory DateLeaders.fromJson(JsonReader r) => DateLeaders(
    leaders: sessionLeadersOf(r),
    capacity: r.integer('capacity'),
    kind: r.stringOrNull('kind'),
    ownLeaders: r.isTrue('own_leaders'),
    ownCapacity: r.isTrue('own_capacity'),
    booked: r.intOrNull('booked') ?? 0,
  );

  final List<SessionLeader> leaders;
  final int capacity;

  /// What the date already is beside its entry ('moved', 'restaffed', 'places', 'cancelled'); null when it is as planned.
  final String? kind;
  final bool ownLeaders;
  final bool ownCapacity;
  final int booked;
}

/// What is wrong with the places written for one date, or that they close it for new bookings.
enum DatePlaces {
  /// No number, or outside what a class may hold.
  outOfRange,

  /// Fewer than are booked.
  belowBooked,

  /// Exactly those booked: nobody else can book, and whoever asks waits.
  full,
  open;

  /// Judges [places] against [booked] and the most a class may hold, [most].
  static DatePlaces judge(int? places, {required int booked, required int most}) => switch (places) {
    null => outOfRange,
    final p when p < 1 || p > most => outOfRange,
    final p when p < booked => belowBooked,
    final p when booked > 0 && p == booked => full,
    _ => open,
  };
}
