// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the planner's draft: the changes to the timetable a business plans for a week, kept apart from the
// timetable until they are published together (1092). A change is an entry made or changed (its whole shape, as the
// timetable's form writes it), or one date of an entry moved, restaffed or cancelled; each is planned on the revision of
// its entry. Drag, form and keys all make one of these; the server applies them in order, all or none.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, clockFromMinutes, isoDay;
import 'package:meta/meta.dart';

import 'class_begun.dart';
import 'session_leaders.dart';
import 'session_timetable.dart';

/// What becomes of one date of an entry.
@immutable
sealed class DateChange {
  const DateChange({this.own});

  /// The leaders and the places the date has of its own; null leaves them as they are.
  final DateOwn? own;

  /// What the server's command reads (session_exception_save's p_change).
  Map<String, Object?> toPayload();
}

/// The date has no session.
final class DateCancelled extends DateChange {
  const DateCancelled();

  @override
  Map<String, Object?> toPayload() => const {'kind': 'cancelled'};
}

/// The date's session runs on [date] at [startMinute], with another practitioner or room when given.
final class DateMoved extends DateChange {
  const DateMoved({required this.date, required this.startMinute, this.practitionerId, this.roomId, super.own});

  final DateTime date;
  final int startMinute;
  final String? practitionerId;
  final String? roomId;

  @override
  Map<String, Object?> toPayload() => {
    'kind': 'moved',
    'moved_to_date': isoDay(date),
    'moved_to_time': clockFromMinutes(startMinute),
    'practitioner_id': practitionerId,
    'room_id': roomId,
    ...?own?.toPayload(),
  };
}

/// The date's session keeps its time, with other leaders or another room.
final class DateRestaffed extends DateChange {
  const DateRestaffed({this.practitionerId, this.roomId, super.own})
    : assert(practitionerId != null || roomId != null || own != null, 'a restaffed date names who or where');

  final String? practitionerId;
  final String? roomId;

  @override
  Map<String, Object?> toPayload() => {
    'kind': 'restaffed',
    'practitioner_id': practitionerId,
    'room_id': roomId,
    ...?own?.toPayload(),
  };
}

/// The date's session is as the timetable says, with other places.
final class DatePlacesSet extends DateChange {
  const DatePlacesSet(int capacity) : _capacity = capacity;

  final int _capacity;

  @override
  DateOwn get own => DateOwn(capacity: _capacity);

  @override
  Map<String, Object?> toPayload() => {'kind': 'places', ...own.toPayload()};
}

/// #3636 -- what becomes of the booked classes a change touches (1167): kept as they were, moved with the change (the
/// people keep their place and are told), or cancelled (the people are let go, paid back and told).
enum BookedAnswer {
  keep('keep'),
  move('move'),
  cancel('cancel');

  const BookedAnswer(this.wire);

  final String wire;

  /// An answer this app does not know reads as keep: the server's own default.
  static BookedAnswer of(String? wire) => values.where((a) => a.wire == wire).firstOrNull ?? keep;
}

/// One change of a draft.
@immutable
sealed class PlanChange {
  const PlanChange({this.booked = BookedAnswer.keep});

  /// The entry it changes; null for a new one.
  String? get entryId;

  /// #3636 -- what becomes of the booked classes it touches; sent at Publish (session_change_set_publish's `booked`).
  final BookedAnswer booked;

  /// The same change with [answer] for its booked classes.
  PlanChange withBooked(BookedAnswer answer);

  /// Whether the change takes its class off the timetable: its booked classes are kept or cancelled, never moved.
  bool get removes;

  /// The `booked` an item carries: only an answer other than keep, so a draft without one reads as before.
  Map<String, Object?> get _bookedItem => booked == BookedAnswer.keep ? const {} : {'booked': booked.wire};

  /// What the server's draft holds (one element of session_change_sets.items).
  Map<String, Object?> toItem();
}

/// An entry made ([entryId] null) or changed from [expectedRevision].
final class EntryPlanned extends PlanChange {
  const EntryPlanned(this.entry, {this.entryId, this.expectedRevision, this.from, super.booked})
    : assert((entryId == null) == (expectedRevision == null), 'a changed entry names the revision it was read at'),
      assert(from == null || entryId != null, 'only an entry that is there has dates before the change');

  final TimetableEntryDraft entry;
  @override
  final String? entryId;
  final int? expectedRevision;

  /// The first date the change is for: those before stay what they are. Null for all to come. On the same weekday only.
  final DateTime? from;

  @override
  PlanChange withBooked(BookedAnswer answer) =>
      EntryPlanned(entry, entryId: entryId, expectedRevision: expectedRevision, from: from, booked: answer);

  @override
  bool get removes => entry.retired;

  @override
  Map<String, Object?> toItem() => {
    'kind': 'entry',
    'entry_id': entryId,
    'expected_revision': expectedRevision,
    'entry': entry.toPayload(),
    if (from case final from?) 'from': isoDay(from),
    ..._bookedItem,
  };
}

/// One date of an entry changed ([change]) or given back to the entry ([change] null), from [expectedRevision].
final class DatePlanned extends PlanChange {
  const DatePlanned({
    required this.entryId,
    required this.expectedRevision,
    required this.recurrenceDate,
    required this.change,
    this.travelReason,
    super.booked,
  });

  @override
  final String entryId;
  final int expectedRevision;
  final DateTime recurrenceDate;
  final DateChange? change;

  /// Why the planner goes on although the time to get there from another place is short; kept in the change itself.
  final String? travelReason;

  /// The same change, sent on with [reason] over a short way.
  DatePlanned withTravelReason(String reason) => DatePlanned(
    entryId: entryId,
    expectedRevision: expectedRevision,
    recurrenceDate: recurrenceDate,
    change: change,
    travelReason: reason,
    booked: booked,
  );

  @override
  PlanChange withBooked(BookedAnswer answer) => DatePlanned(
    entryId: entryId,
    expectedRevision: expectedRevision,
    recurrenceDate: recurrenceDate,
    change: change,
    travelReason: travelReason,
    booked: answer,
  );

  @override
  bool get removes => change is DateCancelled;

  @override
  Map<String, Object?> toItem() => {
    'kind': 'exception',
    'entry_id': entryId,
    'expected_revision': expectedRevision,
    'recurrence_date': isoDay(recurrenceDate),
    'change': switch (change?.toPayload()) {
      final payload? when travelReason != null => {...payload, 'travel_reason': travelReason},
      final payload => payload,
    },
    ..._bookedItem,
  };
}

/// A business's draft: its changes in the order they are applied, at the revision read.
@immutable
class SessionChangeSet {
  const SessionChangeSet({required this.id, required this.revision, this.changes = const []});

  final String id;
  final int revision;
  final List<PlanChange> changes;
}

/// What a publication refused: the refusal's own code and detail, the change it names (from 0), and the day a clash
/// falls on.
@immutable
class PublishRefusal {
  const PublishRefusal({this.code, this.details, this.position, this.day});

  /// Reads the server's hint: `item:<n>` (from 1), then the refusal's own hint (a day).
  factory PublishRefusal.of({String? code, String? details, String? hint}) {
    final match = RegExp(r'^item:(\d+)\s*(.*)$').firstMatch(hint ?? '');
    return PublishRefusal(
      code: code,
      details: details,
      position: match == null ? null : int.parse(match.group(1)!) - 1,
      day: switch (match?.group(2)) {
        final d? when d.isNotEmpty => d,
        _ => match == null ? hint : null,
      },
    );
  }

  final String? code;
  final String? details;
  final int? position;
  final String? day;
}

/// A booked session a publication left as it was (1131): its time, room and practitioner stay the old ones.
typedef KeptSession = ({String sessionId, DateTime startsAt, String serviceId});

/// A date a publication could not make so, its room being booked as a place or reserved then: the class and the day. It is
/// not given, or stays as it was.
typedef DateNotGiven = ({String serviceId, DateTime day});

/// What a publication did: how many changes it applied, the booked sessions it kept as they were, moved with their
/// people and called off for them (1167), each in the order they start, and the dates it could not make so.
@immutable
class PlanPublished {
  const PlanPublished({
    required this.applied,
    this.kept = const [],
    this.moved = const [],
    this.calledOff = const [],
    this.notGiven = const [],
    this.begun = const [],
    this.notified = true,
  });

  /// session_change_set_publish's answer; a server before 1167 names no moved or called-off session, and an older one
  /// than this app no date it could not make so and no class that has begun.
  factory PlanPublished.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_change_set_publish');
    List<KeptSession> listed(String key) => [
      for (final s in r.list(key).map((k) => JsonReader.of(k, context: 'session_change_set_publish.$key')))
          (sessionId: s.string('session_id'), startsAt: s.dateTime('starts_at'), serviceId: s.string('service_id')),
    ];
    return PlanPublished(
      applied: r.list('applied').length,
      kept: listed('kept'),
      moved: listed('moved'),
      calledOff: listed('called_off'),
      notGiven: [
        for (final date in r.list('not_given').map((d) => JsonReader.of(d, context: 'session_change_set_publish.not_given')))
          (serviceId: date.string('service_id'), day: DateTime.parse(date.string('day'))),
      ],
      begun: [
        for (final one in r.list('begun').map((b) => JsonReader.of(b, context: 'session_change_set_publish.begun')))
          (
            sessionId: one.stringOrNull('session_id'),
            serviceId: one.string('service_id'),
            startsAt: one.dateTime('starts_at'),
            reason: BegunReason.of(one.string('reason')),
          ),
      ],
      notified: r.boolOr('notified', fallback: true),
    );
  }

  final int applied;
  final List<KeptSession> kept;
  final List<KeptSession> moved;
  final List<KeptSession> calledOff;
  final List<DateNotGiven> notGiven;

  /// The classes the changes left as they were because they have begun, or because their new hour is over.
  final List<BegunClass> begun;

  /// #3636 -- whether the people moved or called off were told: not while the session notices are off (13 Dec).
  final bool notified;
}

/// Where a business's drafts are kept and published.
abstract interface class SessionChangeSetPort {
  /// The business's open draft, the latest; null when it has none.
  Future<SessionChangeSet?> draft(String workspaceId);

  /// [changes] saved whole as a new draft ([id] null) or over [revision].
  Future<SessionChangeSet> save(String workspaceId, List<PlanChange> changes, {String? id, int? revision});

  /// The draft applied, once per [requestId]: the changes applied and the booked sessions kept.
  Future<PlanPublished> publish(String workspaceId, {required String id, required int revision, required String requestId});
}
