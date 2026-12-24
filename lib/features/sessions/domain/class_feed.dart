// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4993 -- the class directory's answer (class_feed_v1), typed: the classes a business publishes or a person may book,
// the business's own switch and the teachers' opt-ins. The server decides who sees what; nothing here judges it.
import 'session_booking.dart';
import 'session_leaders.dart';

/// Who may see a published class. [unknown] answers an audience this app does not know.
enum ClassAudience {
  off('off'),
  members('members'),
  registered('registered'),
  unknown('');

  const ClassAudience(this.wire);

  final String wire;

  /// The three a manager chooses from, in the order shown.
  static const choices = [off, members, registered];

  static ClassAudience of(String? wire) =>
      values.where((a) => a != unknown && a.wire == wire).firstOrNull ?? unknown;
}

/// One upcoming class of the directory.
final class ClassListing {
  const ClassListing({
    required this.id,
    required this.workspace,
    required this.service,
    required this.start,
    required this.end,
    required this.capacity,
    required this.left,
    this.name,
    this.teacher,
    this.price = 0,
    this.currency,
    this.public = false,
    this.audience = ClassAudience.off,
    this.state = SessionBookingState.unknown,
    this.booking,
    this.deadline,
    this.serviceId,
    this.level,
    this.practitioner,
    this.timeZone,
    this.leaders = const [],
  });

  final String id;
  final String workspace;
  final String service;
  final String? name;
  final String? teacher;
  final DateTime start;
  final DateTime end;
  final int capacity;
  final int left;

  /// Minor units; 0 is free.
  final int price;
  final String? currency;

  /// Whether the business and its teacher allow all accounts to see it.
  final bool public;
  final ClassAudience audience;

  /// The person's own booking of the class, [SessionBookingState.unknown] when there is none.
  final SessionBookingState state;
  final String? booking;
  final DateTime? deadline;

  /// #3634 -- the service it is a session of, the service's level, the practitioner (only where the teacher is named)
  /// and the business's time zone; null from a server before them.
  final String? serviceId;
  final String? level;
  final String? practitioner;
  final String? timeZone;

  /// Who leads the class, as far as the server names them to this reader: a public answer may leave out the lead. Empty
  /// from a server before the leaders, which names the [teacher] alone.
  final List<SessionLeader> leaders;

  /// The names shown with the class, in their order; empty when nobody is named.
  List<String> get leaderNames =>
      leaders.isEmpty ? [?teacher] : [for (final l in leaders) if (l.name.isNotEmpty) l.name];

  /// The teachers named, whom the class is found under; an organiser is not one.
  List<({String id, String name})> get teachers => leaders.isEmpty
      ? [if ((practitioner, teacher) case (final id?, final name?)) (id: id, name: name)]
      : [for (final l in leaders) if (l.teaches && l.name.isNotEmpty) (id: l.practitionerId, name: l.name)];

  /// The audience shown as chosen: all accounts falls back to members while the class may not be public.
  ClassAudience get shownAudience =>
      audience == ClassAudience.registered && !public ? ClassAudience.members : audience;

  /// Whether a person may book or take a place now.
  bool get bookable => left > 0 || state == SessionBookingState.offered;
}

/// A teacher's own switch to offer their classes to all accounts.
final class ClassTeacherOptIn {
  const ClassTeacherOptIn({required this.id, required this.workspace, required this.name, required this.enabled});

  final String id;
  final String workspace;
  final String name;
  final bool enabled;
}

/// One page of the directory.
final class ClassFeed {
  const ClassFeed({this.enabled = false, this.configure = false, this.teachers = const [], this.items = const []});

  /// Whether the business allows public classes.
  final bool enabled;

  /// Whether this person may change the business's switch.
  final bool configure;
  final List<ClassTeacherOptIn> teachers;
  final List<ClassListing> items;
}
