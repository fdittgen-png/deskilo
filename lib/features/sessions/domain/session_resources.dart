// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630 (studio S1) -- what a business keeps to give sessions: its rooms (name, kind, capacity) and its practitioners (the
// name and lines the public page may show, the services each gives, weekly hours). The server keeps them (1065) and decides
// every rule; whoever manages the services writes them while the sessions are on. Nothing is deleted: a room or a practitioner
// is retired. A practitioner's link to a member is written elsewhere (#3855), never here.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// A room of the business.
@immutable
class SessionRoom {
  const SessionRoom({required this.id, required this.name, this.kind = '', this.capacity = 1, this.retired = false});

  factory SessionRoom.fromRow(Map<String, Object?> row) {
    final r = JsonReader.of(row, context: 'session_rooms');
    return SessionRoom(
      id: r.string('id'),
      name: r.string('name'),
      kind: r.stringOr('kind'),
      capacity: r.intOrNull('capacity') ?? 1,
      retired: r.stringOrNull('retired_at') != null,
    );
  }

  final String id;
  final String name;

  /// '' = any kind.
  final String kind;
  final int capacity;
  final bool retired;
}

/// One span of a practitioner's week: the day (1 Monday .. 7 Sunday) and the minutes of the day it starts and ends.
typedef WeeklyHours = ({int weekday, int startMinute, int endMinute});

/// A practitioner of the business.
@immutable
class SessionPractitioner {
  const SessionPractitioner({
    required this.id,
    required this.displayName,
    this.publicLines = '',
    this.publicConsent = false,
    this.linkedToMember = false,
    this.serviceIds = const {},
    this.hours = const [],
    this.retired = false,
  });

  final String id;
  final String displayName;

  /// What the public page may show beside the name.
  final String publicLines;

  /// Whether the practitioner agreed to be shown on the public page.
  final bool publicConsent;

  /// Whether the practitioner is linked to a member of the business (#3855 writes the link).
  final bool linkedToMember;

  /// The services the practitioner gives.
  final Set<String> serviceIds;

  /// The weekly hours, in order of day and start.
  final List<WeeklyHours> hours;
  final bool retired;
}

/// What a person saves of a practitioner.
@immutable
class PractitionerDraft {
  const PractitionerDraft({required this.displayName, this.publicLines = '', this.serviceIds = const {}, this.hours = const []});

  final String displayName;
  final String publicLines;
  final Set<String> serviceIds;
  final List<WeeklyHours> hours;
}

/// The bounds the server checks (1065).
abstract final class SessionResourceLimits {
  static const int nameMaxLength = 80;
  static const int kindMaxLength = 40;
  static const int publicLinesMaxLength = 500;
  static const int maxCapacity = 1000;
}

/// The port the screens use. A refusal is the server's (DKO01, DKN01, 42501).
abstract interface class SessionResourceRepository {
  Future<List<SessionRoom>> rooms(String workspaceId);

  Future<SessionRoom> saveRoom(String workspaceId, {String? id, required String name, String kind = '', int capacity = 1});

  /// [retiredAt] null brings the room back.
  Future<void> setRoomRetired(String workspaceId, String id, {required DateTime? retiredAt});

  Future<List<SessionPractitioner>> practitioners(String workspaceId);

  Future<SessionPractitioner> savePractitioner(String workspaceId, PractitionerDraft draft, {String? id});

  /// [retiredAt] null brings the practitioner back.
  Future<void> setPractitionerRetired(String workspaceId, String id, {required DateTime? retiredAt});
}
