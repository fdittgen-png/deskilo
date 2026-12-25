// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4352 / #4733 -- how a practitioner works for the business: dated engagements, several at once (the owner's clarification
// of 12 Dec). The same person may be the owner, an employee, an independent contractor or supplied by another business,
// each from one day to another, and two kinds may run at the same time; two engagements of one kind never overlap. An
// employee names a member of the business, a contractor or a supplied practitioner one of its suppliers. A practitioner
// kept from before has one engagement "not stated" (1184), and one without any reads the same. The server keeps them and
// decides every rule (1184); these are the rules a sheet checks before it asks.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show JsonReader, clockFromMinutes, isoDay;
import 'package:meta/meta.dart';

import 'session_resources.dart' show PractitionerHours, WeeklyHours;

/// The kind of an engagement, as the server names it ([wire]). [unknown] is a kind this app does not know: shown as not
/// stated, never acted on.
enum EngagementKind {
  owner('owner'),
  employee('employee'),
  contractor('contractor'),
  supplied('supplied'),
  unstated('unstated'),
  unknown('');

  const EngagementKind(this.wire);

  final String wire;

  static EngagementKind of(String? wire) =>
      values.where((k) => k != unknown && k.wire == wire).firstOrNull ??
      unknown;

  /// The kinds a person may add: "not stated" is what a practitioner kept from before has, never a choice.
  static const List<EngagementKind> choices = [
    owner,
    employee,
    contractor,
    supplied,
  ];

  /// Whether the engagement names a member of the business.
  bool get namesMember => this == employee;

  /// Whether the engagement names a supplier of the business.
  bool get namesSupplier => this == contractor || this == supplied;

  /// Whether it says how the person works ([unstated] and [unknown] do not).
  bool get stated => choices.contains(this);
}

/// One engagement of a practitioner, as the reader answers it (session_practitioner_engagements_v1): [memberId] and
/// [employed] only to whoever reads the pay, [supplierId] and [supplierName] only to whoever manages the purchases.
@immutable
class PractitionerEngagement {
  const PractitionerEngagement({
    required this.id,
    required this.practitionerId,
    required this.kind,
    this.validFrom,
    this.validUntil,
    this.memberId,
    this.employed,
    this.supplierId,
    this.supplierName,
    this.serviceIds = const {},
    this.roomIds = const {},
    this.hours = const [],
  });

  factory PractitionerEngagement.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'practitioner engagement');
    final employment = r.objectOrNull('employment');
    return PractitionerEngagement(
      id: r.string('id'),
      practitionerId: r.string('practitioner_id'),
      kind: EngagementKind.of(r.stringOrNull('kind')),
      validFrom: _day(r.stringOrNull('valid_from')),
      validUntil: _day(r.stringOrNull('valid_until')),
      memberId: r.stringOrNull('member_id'),
      employed: employment?.isTrue('employed'),
      supplierId: r.stringOrNull('supplier_id'),
      supplierName: r.stringOrNull('supplier_name'),
      serviceIds: {...r.strings('service_ids')},
      roomIds: {...r.strings('room_ids')},
      hours: [
        for (final h in r.list('hours').map(JsonReader.of))
          (
            weekday: h.integer('weekday'),
            startMinute: _minute(h.string('starts')),
            endMinute: _minute(h.string('ends')),
          ),
      ],
    );
  }

  final String id;
  final String practitionerId;
  final EngagementKind kind;

  /// The first day (none: a practitioner kept from before, whose start is not known).
  final DateTime? validFrom;

  /// The day it no longer runs (exclusive); none: it goes on.
  final DateTime? validUntil;
  final String? memberId;

  /// The employment record of the member, read with the pay right: whether the business records the member as employed.
  final bool? employed;
  final String? supplierId;
  final String? supplierName;

  /// The services the person gives under this engagement; none named: every service they give.
  final Set<String> serviceIds;

  /// The rooms it is for; none: every room.
  final Set<String> roomIds;

  /// The week it has of its own; none: the practitioner's.
  final List<WeeklyHours> hours;

  /// Whether a session in [roomId] may be given under it.
  bool takesRoom(String roomId) => roomIds.isEmpty || roomIds.contains(roomId);

  /// Whether a session of [serviceId] may be given under it.
  bool covers(String serviceId) => serviceIds.isEmpty || serviceIds.contains(serviceId);

  /// Whether it runs on [day] (a date).
  bool runsOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return (validFrom == null || !d.isBefore(validFrom!)) &&
        (validUntil == null || d.isBefore(validUntil!));
  }

  /// Whether it has ended by [day]: it no longer runs, and it will not.
  bool endedBy(DateTime day) =>
      validUntil != null &&
      !DateTime(day.year, day.month, day.day).isBefore(validUntil!);
}

DateTime? _day(String? iso) {
  if (iso == null) return null;
  final d = DateTime.parse(iso);
  return DateTime(d.year, d.month, d.day);
}

/// The minute of the day a wall time of the server names (09:30:00); its 24:00:00 is the end of the day.
int _minute(String clock) {
  final parts = clock.split(':');
  return int.parse(parts[0]) * Duration.minutesPerHour + int.parse(parts[1]);
}

/// Where and when an engagement is for: its rooms and its week, each empty where it has none of its own.
typedef EngagementPlace = ({Set<String> roomIds, List<WeeklyHours> hours});

/// What a sheet changes of the rooms and the hours of an engagement that is there; null leaves what it has.
@immutable
class EngagementPlaceChange {
  const EngagementPlaceChange({this.roomIds, this.hours});

  /// What makes [held] an engagement for [next]: only what differs.
  factory EngagementPlaceChange.between(PractitionerEngagement held, EngagementPlace next) {
    final before = PractitionerHours.sortedWeekly(held.hours), after = PractitionerHours.sortedWeekly(next.hours);
    final sameRooms = held.roomIds.length == next.roomIds.length && held.roomIds.containsAll(next.roomIds);
    final sameHours = before.length == after.length && before.indexed.every((h) => h.$2 == after[h.$1]);
    return EngagementPlaceChange(roomIds: sameRooms ? null : next.roomIds, hours: sameHours ? null : after);
  }

  /// Its rooms from now on; empty for every room.
  final Set<String>? roomIds;

  /// Its week from now on; empty for the practitioner's.
  final List<WeeklyHours>? hours;

  /// Whether it leaves the engagement as it is.
  bool get isEmpty => roomIds == null && hours == null;

  /// The fields of the engagement as the save sends them; a list is sent whole.
  Map<String, Object?> toJson() => {
    if (roomIds case final ids?) 'room_ids': [...ids]..sort(),
    if (hours case final week?)
      'hours': [
        for (final h in week)
          {'weekday': h.weekday, 'starts': clockFromMinutes(h.startMinute), 'ends': clockFromMinutes(h.endMinute)},
      ],
  };
}

/// An engagement a sheet adds: its kind, its first day, its end if known, and the member or supplier it names.
@immutable
class EngagementDraft {
  const EngagementDraft({
    required this.kind,
    required this.validFrom,
    this.validUntil,
    this.memberId,
    this.supplierId,
    this.serviceIds = const {},
    this.place = (roomIds: const {}, hours: const []),
  });

  final EngagementKind kind;
  final DateTime validFrom;
  final DateTime? validUntil;
  final String? memberId;
  final String? supplierId;

  /// The services it covers, among those the practitioner gives; none chosen covers them all.
  final Set<String> serviceIds;

  /// The rooms and the hours it has of its own.
  final EngagementPlace place;

  /// The same engagement for [place].
  EngagementDraft at(EngagementPlace place) => EngagementDraft(
    kind: kind,
    validFrom: validFrom,
    validUntil: validUntil,
    memberId: memberId,
    supplierId: supplierId,
    serviceIds: serviceIds,
    place: place,
  );

  Map<String, Object?> toJson() => {
    'kind': kind.wire,
    'valid_from': isoDay(validFrom),
    if (validUntil != null) 'valid_until': isoDay(validUntil!),
    if (kind.namesMember) 'member_id': memberId,
    if (kind.namesSupplier) 'supplier_id': supplierId,
    if (serviceIds.isNotEmpty) 'service_ids': [...serviceIds],
    ...EngagementPlaceChange(
      roomIds: place.roomIds.isEmpty ? null : place.roomIds,
      hours: place.hours.isEmpty ? null : place.hours,
    ).toJson(),
  };
}

/// What a sheet changes of a practitioner's engagements: those it ends (by id, on the day given), those it gives other
/// rooms or hours, and those it adds. An engagement none of them names is kept as it is.
@immutable
class EngagementChanges {
  const EngagementChanges({this.ended = const {}, this.placed = const {}, this.added = const []});

  /// The engagements ended, by id: the day each no longer runs.
  final Map<String, DateTime> ended;

  /// The engagements given other rooms or hours, by id.
  final Map<String, EngagementPlaceChange> placed;
  final List<EngagementDraft> added;

  bool get isEmpty => ended.isEmpty && placed.isEmpty && added.isEmpty;

  /// As the practitioner's save sends it (`p_engagements`, 1184): those that are there first, each with what changes of it
  /// and nothing else, then the additions.
  List<Map<String, Object?>> toJson() => [
    for (final id in {...ended.keys, ...placed.keys})
      {
        'id': id,
        if (ended[id] case final until?) 'valid_until': isoDay(until),
        ...?placed[id]?.toJson(),
      },
    for (final a in added) a.toJson(),
  ];
}

/// What can be wrong with an engagement a person adds, before it is sent.
enum EngagementProblem {
  /// An employee without a member, or a contractor or a supplied practitioner without a supplier.
  linkMissing,

  /// It ends on or before the day it starts.
  endNotAfterStart,

  /// It meets another engagement of the same kind.
  overlap,
}

/// The rules of an engagement a sheet adds, against the engagements the practitioner keeps ([held], with the ends the
/// sheet already set in [ended]) and those the sheet adds before it ([others]). Half-open: one ending on a day and the
/// next starting that day do not meet.
EngagementProblem? engagementProblem(
  EngagementDraft draft, {
  List<PractitionerEngagement> held = const [],
  Map<String, DateTime> ended = const {},
  List<EngagementDraft> others = const [],
}) {
  if ((draft.kind.namesMember && draft.memberId == null) ||
      (draft.kind.namesSupplier && draft.supplierId == null)) {
    return EngagementProblem.linkMissing;
  }
  if (draft.validUntil != null && !draft.validUntil!.isAfter(draft.validFrom)) {
    return EngagementProblem.endNotAfterStart;
  }
  bool meets(DateTime? from, DateTime? until) =>
      (until == null || draft.validFrom.isBefore(until)) &&
      (draft.validUntil == null ||
          from == null ||
          from.isBefore(draft.validUntil!));
  final clash =
      held.any(
        (e) =>
            e.kind == draft.kind &&
            meets(e.validFrom, ended[e.id] ?? e.validUntil),
      ) ||
      others.any(
        (o) => o.kind == draft.kind && meets(o.validFrom, o.validUntil),
      );
  return clash ? EngagementProblem.overlap : null;
}

/// Why a kind cannot be chosen in this business, or null when it can: a contractor and a supplied practitioner name a
/// supplier, which needs the purchases.
enum EngagementKindBlock { purchasesOff }

EngagementKindBlock? engagementKindBlock(
  EngagementKind kind, {
  required bool purchasesOn,
}) => kind.namesSupplier && !purchasesOn
    ? EngagementKindBlock.purchasesOff
    : null;

/// The port the sheet reads through. A refusal is the server's (DKN01: no right to read the practitioners).
abstract interface class PractitionerEngagementReader {
  /// The engagements of [practitionerId], by their first day ("not stated" first).
  Future<List<PractitionerEngagement>> engagements(
    String workspaceId,
    String practitionerId,
  );
}
