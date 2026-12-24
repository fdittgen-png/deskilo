// SPDX-License-Identifier: AGPL-3.0-or-later
import 'change.dart';
import 'item.dart';

/// What the host made of a change.
sealed class ChangeResult<T> {
  const ChangeResult();
}

/// It stands. [undo] takes it back; without one the board offers no undo.
final class Applied<T> extends ChangeResult<T> {
  const Applied({this.undo});

  final BoardChange<T>? undo;
}

/// It does not stand: for a reason the board knows ([issue]), or for the host's, in [words]. [instead] is the nearest
/// placement that would stand.
final class Refused<T> extends ChangeResult<T> {
  const Refused({this.issue = BoardIssue.other, this.words, this.instead});

  final BoardIssue issue;
  final String? words;
  final Placement? instead;
}

/// The person closed the host's question; nothing happened and nothing is said.
final class Declined<T> extends ChangeResult<T> {
  const Declined();
}

/// [apply] for a host whose every change builds on what the one before it left: each waits until that one was answered.
Future<ChangeResult<T>> Function(BoardChange<T> change) inTurn<T>(
  Future<ChangeResult<T>> Function(BoardChange<T> change) apply,
) {
  Future<void> last = Future.value();
  return (change) {
    final done = last.then((_) => apply(change));
    // what went wrong is told to whoever made the change, not to the next one
    last = done.then((_) {}, onError: (Object _) {});
    return done;
  };
}

/// A change that was turned down, and why.
typedef RefusedChange<T> = ({BoardChange<T> change, Refused<T> because});

/// The editing of a board, without any widget: one change at a time in the person's hand, checked while it moves; the
/// changes on their way to the host, shown as if they stood; and the way back.
///
/// ```text
/// at rest ── begin ──▶ in hand ── propose ──▶ in hand ── commit ──▶ on its way ──▶ Applied: kept, may be undone
///    ▲                    │                                              ├──▶ Refused: back, with the reason
///    └────── cancel ◀─────┘                                              └──▶ Declined: back, nothing said
/// ```
final class EditSession<T> {
  EditSession({required this.apply, required this.facts, this.rules = const [], this.onChanged, this.onCarried});

  /// Hands a change to the host. It answers, it does not throw.
  Future<ChangeResult<T>> Function(BoardChange<T> change) apply;

  /// What the rules look at, read again for each proposal.
  BoardFacts<T> Function() facts;
  List<BoardRule<T>> rules;

  /// Called when something was taken up or let go, or an answer came.
  void Function()? onChanged;

  /// Called for each step of what is in hand, and for nothing else: only the hand is drawn anew then.
  void Function()? onCarried;

  BoardChange<T>? _inHand;
  Verdict _verdict = const Fits();
  RefusedChange<T>? _refusal;
  final _pending = <BoardChange<T>>[];
  final _onTheirWay = <BoardChange<T>>{};
  final _undo = <BoardChange<T>>[];
  final _redo = <BoardChange<T>>[];

  /// The change the person holds, or null at rest.
  BoardChange<T>? get inHand => _inHand;

  /// What the rules say of [inHand].
  Verdict get verdict => _verdict;

  /// The last answer that was a no, until the next change begins.
  RefusedChange<T>? get refusal => _refusal;

  /// The change that [undo] would make, null when there is none: it stands [BoardChange.before] where the last one put it.
  BoardChange<T>? get undoes => _undo.lastOrNull;
  bool get canRedo => _redo.isNotEmpty;

  bool isSaving(String itemId) => _onTheirWay.any((change) => change.item?.id == itemId);

  /// Where new items will stand once the host has made them.
  List<Placement> get arriving => [
    for (final change in _onTheirWay)
      if (change.item == null) change.after!,
  ];

  /// The changes of items the host's data does not show yet, in the order they were made.
  List<BoardChange<T>> get pending => List.unmodifiable(_pending);

  /// [items] as the board shows them: a change on its way counts as done.
  List<BoardItem<T>> shown(Iterable<BoardItem<T>> items) {
    final last = {for (final change in _pending) change.item!.id: change};
    return [
      for (final item in items)
        if (!last.containsKey(item.id)) item else if (last[item.id]!.after case final placement?) item.at(placement),
    ];
  }

  /// Takes up [item], or a new one at [placement]. False while the same item is still on its way.
  bool begin(Placement placement, {BoardItem<T>? item}) {
    if (item != null && isSaving(item.id)) return false;
    _refusal = null;
    _hold(BoardChange(item: item, before: item?.placement, after: placement));
    _notify();
    return true;
  }

  /// Holds the change over [after]; the rules answer at once.
  void propose(Placement after) {
    final held = _inHand;
    if (held == null || held.after == after) return;
    _hold(BoardChange(item: held.item, before: held.before, after: after));
    onCarried?.call();
  }

  /// Puts the change back without a word.
  void cancel() {
    if (_inHand == null) return;
    _inHand = null;
    _verdict = const Fits();
    _notify();
  }

  /// Lets go. A change that alters nothing or that the rules block goes back; any other is handed to the host.
  Future<void> commit() async {
    final change = _inHand;
    if (change == null) return;
    final verdict = _verdict;
    cancel();
    if (change.changesNothing) return;
    if (verdict is Blocks) {
      _refusal = (change: change, because: Refused(issue: verdict.issue, words: verdict.words));
      _notify();
      return;
    }
    await _send(
      change,
      onDone: (undo) {
        _redo.clear();
        if (undo != null) _undo.add(undo);
      },
    );
  }

  /// Makes the change that was turned down at the placement offered instead of its own.
  Future<void> takeInstead() async {
    if (_refusal case (:final change, because: Refused(:final instead?)) when begin(instead, item: change.item)) {
      await commit();
    }
  }

  /// Forgets the last refusal: the person has read it.
  void dismiss() {
    _refusal = null;
    _notify();
  }

  /// Removes [item] through the same door as every change.
  Future<void> remove(BoardItem<T> item) async {
    if (isSaving(item.id)) return;
    _hold(BoardChange.of(item, null));
    await commit();
  }

  Future<void> undo() => _step(_undo, _redo);

  Future<void> redo() => _step(_redo, _undo);

  /// Tells of a change the host made by itself, in a form: it is taken back like every other, by [undo].
  void made(BoardChange<T> undo) {
    _redo.clear();
    _undo.add(undo);
    _notify();
  }

  /// Forgets what could be taken back: the host closed a chapter, and no step leads behind it.
  void forget() {
    _undo.clear();
    _redo.clear();
    _notify();
  }

  /// Tells the session what the host's data says now. While that is still what stood before a change, the change stays
  /// shown: the page was drawn again, the data did not come yet. Anything else replaces what was shown in advance, an
  /// entry that stands where it stood and was called off meanwhile included.
  void settle(Iterable<BoardItem<T>> items) {
    if (_pending.isEmpty) return;
    final known = {for (final item in items) item.id: (item.placement, item.status)};
    for (final id in {for (final change in _pending) change.item!.id}) {
      final own = _pending.where((change) => change.item!.id == id).toList();
      final before = (own.first.before, own.first.item!.status);
      final old = known[id] == before && known[id]?.$1 != own.last.after;
      if (!old && !own.any(_onTheirWay.contains)) _pending.removeWhere(own.contains);
    }
  }

  Future<void> _step(List<BoardChange<T>> from, List<BoardChange<T>> to) async {
    if (from.isEmpty) return;
    final change = from.removeLast();
    await _send(change, onDone: (back) => to.add(back ?? change.inverse));
  }

  Future<void> _send(BoardChange<T> change, {required void Function(BoardChange<T>? undo) onDone}) async {
    _onTheirWay.add(change);
    if (change.item != null) _pending.add(change);
    _refusal = null;
    _notify();
    final ChangeResult<T> result;
    try {
      result = await apply(change);
    } catch (_) {
      _onTheirWay.remove(change);
      _pending.remove(change);
      _refusal = (change: change, because: const Refused(issue: BoardIssue.other));
      _notify();
      rethrow;
    }
    _onTheirWay.remove(change);
    switch (result) {
      case Applied<T>(:final undo):
        onDone(undo);
      case Refused<T>():
        _pending.remove(change);
        _refusal = (change: change, because: result);
      case Declined<T>():
        _pending.remove(change);
    }
    _notify();
  }

  void _hold(BoardChange<T> change) {
    _inHand = change;
    _verdict = judge(change, facts(), rules);
  }

  void _notify() => onChanged?.call();
}
