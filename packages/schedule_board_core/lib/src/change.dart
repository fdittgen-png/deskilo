// SPDX-License-Identifier: AGPL-3.0-or-later
import 'item.dart';
import 'open_hours.dart';
import 'zone.dart';

enum ChangeKind { create, move, resize, remove }

/// One change of a board as a value: where the item stood and where it is to stand. Without [before] it is new, without
/// [after] it goes.
final class BoardChange<T> {
  const BoardChange({this.item, this.before, this.after})
    : assert(before != null || after != null, 'a change has a before or an after');

  /// [item] taken from where it stands to [after].
  BoardChange.of(BoardItem<T> item, Placement? after) : this(item: item, before: item.placement, after: after);

  /// The item as the board had it; null for one that does not exist yet.
  final BoardItem<T>? item;
  final Placement? before;
  final Placement? after;

  ChangeKind get kind => switch ((before, after)) {
    (null, _) => ChangeKind.create,
    (_, null) => ChangeKind.remove,
    (final b?, final a?) => b.length == a.length ? ChangeKind.move : ChangeKind.resize,
  };

  bool get changesNothing => before == after;

  bool get changesResource => before != null && after != null && before!.resourceId != after!.resourceId;

  /// The change that takes this one back.
  BoardChange<T> get inverse => BoardChange(item: item, before: after, after: before);
}

/// The reasons a board knows by itself. A host's own reason is [other], with its words.
enum BoardIssue { notAllowed, closed, taken, tooShort, past, circle, other }

/// What the rules say about a change while it is still in the person's hand.
sealed class Verdict {
  const Verdict();

  bool get allows => this is! Blocks;
}

final class Fits extends Verdict {
  const Fits();
}

/// It may be done, and the person is told [words] first.
final class Warns extends Verdict {
  const Warns(this.issue, [this.words]);

  final BoardIssue issue;
  final String? words;
}

/// It cannot be done.
final class Blocks extends Verdict {
  const Blocks(this.issue, [this.words]);

  final BoardIssue issue;
  final String? words;
}

/// What a rule may look at.
final class BoardFacts<T> {
  const BoardFacts({
    required this.items,
    required this.hours,
    required this.zone,
    required this.now,
    this.resourceHours = const {},
  });

  final List<BoardItem<T>> items;
  final OpenHours hours;

  /// The hours of a resource that differ from the business's.
  final Map<String, OpenHours> resourceHours;
  final BoardZone zone;
  final DateTime now;

  OpenHours hoursOf(String? resourceId) => resourceHours[resourceId] ?? hours;
}

/// One condition a change is held against. A host adds its own beside the ones below.
typedef BoardRule<T> = Verdict Function(BoardChange<T> change, BoardFacts<T> facts);

/// The verdict of [rules] in their order: the first that blocks, else the first that warns, else it fits.
Verdict judge<T>(BoardChange<T> change, BoardFacts<T> facts, List<BoardRule<T>> rules) {
  Verdict said = const Fits();
  for (final rule in rules) {
    final verdict = rule(change, facts);
    if (verdict is Blocks) return verdict;
    if (said is Fits) said = verdict;
  }
  return said;
}

/// Only what the item allows: moving, changing its length, giving it to another resource, removing it.
Verdict withinRights<T>(BoardChange<T> change, BoardFacts<T> facts) {
  final item = change.item;
  if (item == null) return const Fits();
  final act = switch (change.kind) {
    ChangeKind.create => null,
    ChangeKind.move => change.after!.startsWith(change.before!) ? null : ItemAct.move,
    ChangeKind.resize => ItemAct.resize,
    ChangeKind.remove => ItemAct.remove,
  };
  final allowed = (act == null || item.can(act)) && (!change.changesResource || item.can(ItemAct.reassign));
  return allowed ? const Fits() : const Blocks(BoardIssue.notAllowed);
}

/// Nothing is put into the past; an item that already began keeps its start and may still end later.
Verdict notInThePast<T>(BoardChange<T> change, BoardFacts<T> facts) {
  final BoardChange(:before, :after) = change;
  if (after == null) return const Fits();
  if (before != null && after.startsWith(before) && after.end.isAfter(facts.now)) return const Fits();
  return after.start.isBefore(facts.now) ? const Blocks(BoardIssue.past) : const Fits();
}

/// Inside the opening hours of its resource, or of the business.
Verdict withinOpenHours<T>(BoardChange<T> change, BoardFacts<T> facts) {
  final after = change.after;
  if (after == null) return const Fits();
  final hours = facts.hoursOf(after.resourceId);
  for (final day in daysOf(after.start, after.end, facts.zone).days) {
    final span = minutesOn(day, after.start, after.end, facts.zone);
    if (after.allDay ? !hours.isOpenOn(day) : span != null && !hours.covers(day, span)) {
      return const Blocks(BoardIssue.closed);
    }
  }
  return const Fits();
}

/// One item at a time on each resource; called-off items hold nothing.
Verdict oneAtATime<T>(BoardChange<T> change, BoardFacts<T> facts) {
  final after = change.after;
  if (after == null || after.resourceId == null) return const Fits();
  for (final other in facts.items) {
    if (other.id == change.item?.id || other.status == ItemStatus.cancelled) continue;
    if (other.placement.resourceId == after.resourceId && other.placement.overlaps(after)) {
      return Blocks(BoardIssue.taken, other.title);
    }
  }
  return const Fits();
}

/// Not shorter than [minutes].
BoardRule<T> atLeastMinutes<T>(int minutes) =>
    (change, facts) =>
        (change.after?.length.inMinutes ?? minutes) < minutes ? const Blocks(BoardIssue.tooShort) : const Fits();
