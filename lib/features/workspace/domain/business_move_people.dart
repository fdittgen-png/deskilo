// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The people of a business that moved: what one of them is told for the code of the old server, and what the owner reads of all. Pure.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// What the new server says to a code of the old one.
sealed class MoveAnswer {
  const MoveAnswer();

  /// The answer of `business_move_confirm_v1`: a yes with the business, or a refusal, which is no error there.
  factory MoveAnswer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'business_move_confirm_v1');
    if (r.stringOrNull('refused') case final refused?) return MoveRefused(refused, jsonEncode(json));
    return MoveConfirmed(workspaceId: r.string('workspace_id'), name: r.string('name'), waits: r.stringOrNull('status') == 'pending');
  }
}

/// The person has the own member record again.
@immutable
class MoveConfirmed extends MoveAnswer {
  const MoveConfirmed({required this.workspaceId, required this.name, required this.waits});

  /// The business the person is a member of now.
  final String workspaceId;
  final String name;

  /// Whether the business still has to admit the person, as before the move.
  final bool waits;
}

/// The code opens nothing, and why.
@immutable
class MoveRefused extends MoveAnswer {
  const MoveRefused(this.code, this.details);

  /// The number of the refusal.
  final String code;

  /// The answer as it came, with the reason and the day in it. Never the code of the person.
  final String details;
}

/// How a person of the business took the own member record on this server.
enum MoveArrival {
  /// Not yet.
  waiting,

  /// With the code of the old server.
  code,

  /// Without it: nothing says that it is the same person.
  withoutCode,

  /// It is the owner who reads.
  you;

  /// The arrival the server calls [name]. A word this app does not know proves nothing, so it reads as without a code.
  static MoveArrival fromWire(String name) => switch (name) {
    'waiting' => waiting,
    'code' => code,
    'you' => you,
    _ => withoutCode,
  };
}

/// In which room of the business somebody took a place without the code; null where nothing tells them apart.
enum MoveRoom { live, test, both }

/// One person of a business that came from another server, as its owner reads them.
@immutable
class MovedPerson {
  const MovedPerson({
    required this.memberId,
    required this.name,
    required this.arrival,
    this.paused = false,
    this.cameAt,
    this.room,
    this.rights = false,
    this.codeUntil,
    this.somebodyElse = false,
    this.endUntil,
  });

  final String memberId;

  /// The name on this server, or the one the business knew.
  final String name;
  final MoveArrival arrival;

  /// Whether the membership is paused: the old server shows such a person no code.
  final bool paused;

  /// When the person came; null while they have not.
  final DateTime? cameAt;

  /// Where the place was taken without the code; null in a business with one room.
  final MoveRoom? room;

  /// Whether the member record has administrative rights, which whoever comes for it gets.
  final bool rights;

  /// Until when a code of the owner waits for the person; null when there is none.
  final DateTime? codeUntil;

  /// Whether another account gave the code of this person: perhaps a wrong one came.
  final bool somebodyElse;

  /// Until when the owner can end this membership as that of a wrong person; null when that is not possible.
  final DateTime? endUntil;

  /// The same person under another [name], for a page that is filmed.
  MovedPerson named(String name) => MovedPerson(
    memberId: memberId,
    name: name,
    arrival: arrival,
    paused: paused,
    cameAt: cameAt,
    room: room,
    rights: rights,
    codeUntil: codeUntil,
    somebodyElse: somebodyElse,
    endUntil: endUntil,
  );
}

/// A membership the owner ended because a wrong person had come.
@immutable
class EndedMembership {
  const EndedMembership({required this.name, required this.endedAt, required this.reason});

  /// The name of the account that lost it; empty when the account is gone.
  final String name;
  final DateTime endedAt;

  /// Why, in the words of the owner; empty once the member was erased.
  final String reason;
}

/// What the owner reads of the people of a business that came from another server.
@immutable
class MovedPeople {
  const MovedPeople(this.people, {this.ended = const []});

  final List<MovedPerson> people;

  /// The memberships that were ended, the last one first.
  final List<EndedMembership> ended;
}

/// A code the owner made for one person. It is shown once and kept nowhere.
@immutable
class OwnerCode {
  const OwnerCode(this.code, this.until);

  /// The answer of `business_move_owner_code_v1`.
  factory OwnerCode.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'business_move_owner_code_v1');
    return OwnerCode(r.string('code'), r.dateTime('good_until'));
  }

  final String code;

  /// Until when it opens the member record.
  final DateTime until;
}

/// The names of the businesses in the answer of `business_access_ended_v1`.
List<String> endedAccessFromJson(Object? json) => [
  for (final one in json as List<Object?>? ?? const []) JsonReader.of(one, context: 'business_access_ended_v1').string('name'),
];

/// The room the server names in [rooms].
MoveRoom? _roomOf(Object? rooms) => switch (rooms) {
  ['live'] => MoveRoom.live,
  ['test'] => MoveRoom.test,
  [_, _] => MoveRoom.both,
  _ => null,
};

/// The answer of `business_move_people_v1`; null when the business did not come from another server.
MovedPeople? movedPeopleFromJson(Object? json) {
  final r = JsonReader.of(json, context: 'business_move_people_v1');
  if (!r.boolOr('arrived', fallback: true)) return null;
  final people = [
    for (final one in r.list('people'))
      if (JsonReader.of(one, context: 'business_move_people_v1') case final p)
        MovedPerson(
          memberId: p.string('member_id'),
          name: p.stringOrNull('name') ?? '',
          arrival: MoveArrival.fromWire(p.string('how')),
          paused: p.stringOrNull('status') == 'paused',
          cameAt: p.dateTimeOrNull('came_at'),
          room: _roomOf(p.listOrAbsent('rooms')),
          rights: p.boolOr('rights', fallback: false),
          codeUntil: p.dateTimeOrNull('code_until'),
          somebodyElse: p.dateTimeOrNull('other_at') != null,
          endUntil: p.dateTimeOrNull('undo_until'),
        ),
  ];
  return MovedPeople(
    people,
    ended: [
      for (final one in r.listOrAbsent('ended'))
        if (JsonReader.of(one, context: 'business_move_people_v1') case final e)
          EndedMembership(name: e.stringOrNull('name') ?? '', endedAt: e.dateTime('ended_at'), reason: e.stringOrNull('reason') ?? ''),
    ],
  );
}
