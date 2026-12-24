// SPDX-License-Identifier: AGPL-3.0-or-later

/// Where an item stands: from [start] until [end] (excluded), on one resource when the board has any.
final class Placement {
  const Placement({required this.start, required this.end, this.resourceId, this.allDay = false});

  final DateTime start;
  final DateTime end;

  /// The place, room or person it belongs to; null on a board without resources.
  final String? resourceId;

  /// Whether it stands for whole days: [start] and [end] are then midnights of the board's zone.
  final bool allDay;

  Duration get length => end.difference(start);

  /// Whether it is only a point in time: a message, a reminder, a door that opened.
  bool get isMoment => !allDay && start.isAtSameMomentAs(end);

  /// Whether the two begin at the same moment, however each writes it: in UTC, on the clock here or in a zone of its own.
  bool startsWith(Placement other) => start.isAtSameMomentAs(other.start);

  /// Whether the two share a moment; touching ends do not.
  bool overlaps(Placement other) => start.isBefore(other.end) && other.start.isBefore(end);

  Placement copyWith({DateTime? start, DateTime? end, String? resourceId}) => Placement(
    start: start ?? this.start,
    end: end ?? this.end,
    resourceId: resourceId ?? this.resourceId,
    allDay: allDay,
  );

  @override
  bool operator ==(Object other) =>
      other is Placement &&
      other.startsWith(this) &&
      other.end.isAtSameMomentAs(end) &&
      other.resourceId == resourceId &&
      other.allDay == allDay;

  @override
  int get hashCode => Object.hash(start.microsecondsSinceEpoch, end.microsecondsSinceEpoch, resourceId, allDay);

  @override
  String toString() => '$start..$end${resourceId == null ? '' : ' on $resourceId'}${allDay ? ' (all day)' : ''}';
}

/// What an item is worth on the board: standing, waiting for somebody's word, or called off.
enum ItemStatus { confirmed, waiting, cancelled }

/// What the person may do to an item by hand. The host decides; the board offers nothing else.
enum ItemAct { move, resize, reassign, remove }

/// One entry of a board. [data] is the host's own record, handed back untouched.
final class BoardItem<T> {
  const BoardItem({
    required this.id,
    required this.title,
    required this.placement,
    required this.data,
    this.detail = '',
    this.status = ItemStatus.confirmed,
    this.statusWords = '',
    this.tone,
    this.acts = const {},
  });

  final String id;
  final String title;

  /// What else is said of it: who, where, how many places. A line break parts what stands side by side where there is room.
  final String detail;
  final Placement placement;
  final ItemStatus status;

  /// What waiting or called off is for this one (on the waiting list, not published yet, released); empty for the board's
  /// own word.
  final String statusWords;

  /// What its colour stands for (a service, a person, a kind); the host's theme turns it into a colour.
  final Object? tone;
  final Set<ItemAct> acts;
  final T data;

  DateTime get start => placement.start;
  DateTime get end => placement.end;

  bool can(ItemAct act) => acts.contains(act);

  BoardItem<T> at(Placement placement) => BoardItem(
    id: id,
    title: title,
    placement: placement,
    data: data,
    detail: detail,
    status: status,
    statusWords: statusWords,
    tone: tone,
    acts: acts,
  );
}

/// A row or a column of its own: a desk, a room, a teacher.
final class BoardResource {
  const BoardResource({required this.id, required this.title, this.detail = '', this.group = ''});

  final String id;
  final String title;
  final String detail;

  /// The heading it stands under (a floor, a team); empty for none.
  final String group;
}
