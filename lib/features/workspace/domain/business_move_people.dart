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

  /// The arrival the server calls [name]; an unknown word is a failed read, never "has come".
  static MoveArrival fromWire(String name) => switch (name) {
    'waiting' => waiting,
    'code' => code,
    'without_code' => withoutCode,
    'you' => you,
    _ => throw FormatException('business_move_people_v1 names an unknown arrival', name),
  };
}

/// In which room of the business somebody took a place without the code; null where nothing tells them apart.
enum MoveRoom { live, test, both }

/// One person of a business that came from another server, as its owner reads them.
@immutable
class MovedPerson {
  const MovedPerson({required this.memberId, required this.name, required this.arrival, this.paused = false, this.cameAt, this.room});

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

  /// The same person under another [name], for a page that is filmed.
  MovedPerson named(String name) =>
      MovedPerson(memberId: memberId, name: name, arrival: arrival, paused: paused, cameAt: cameAt, room: room);
}

/// The room the server names in [rooms].
MoveRoom? _roomOf(Object? rooms) => switch (rooms) {
  ['live'] => MoveRoom.live,
  ['test'] => MoveRoom.test,
  [_, _] => MoveRoom.both,
  _ => null,
};

/// The answer of `business_move_people_v1`; null when the business did not come from another server.
List<MovedPerson>? movedPeopleFromJson(Object? json) {
  final r = JsonReader.of(json, context: 'business_move_people_v1');
  if (!r.boolOr('arrived', fallback: true)) return null;
  final people = json is Map ? json['people'] : null;
  if (people is! List) throw const FormatException('business_move_people_v1 told of no people');
  return [
    for (final one in people)
      if (JsonReader.of(one, context: 'business_move_people_v1') case final p)
        MovedPerson(
          memberId: p.string('member_id'),
          name: p.stringOrNull('name') ?? '',
          arrival: MoveArrival.fromWire(p.string('how')),
          paused: p.stringOrNull('status') == 'paused',
          cameAt: p.dateTimeOrNull('came_at'),
          room: _roomOf(one is Map ? one['rooms'] : null),
        ),
  ];
}
