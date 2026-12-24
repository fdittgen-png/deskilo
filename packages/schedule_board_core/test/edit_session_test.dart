// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A change shows at once and is judged before it is sent; refused, the item stands where it stood; undo and redo go
// through the same door as the change.
import 'dart:async';

import 'package:schedule_board_core/schedule_board_core.dart';
import 'package:test/test.dart';

import 'paris.dart';

void main() {
  const zone = Paris();
  final day = Day.of(2026, 2, 3);
  Placement at(int from, int to, {String? on = 'a', Day? of}) =>
      Placement(start: zone.instantOf(of ?? day, from), end: zone.instantOf(of ?? day, to), resourceId: on);
  BoardItem<String> item(String id, Placement placement, {Set<ItemAct>? acts, ItemStatus? status}) => BoardItem(
    id: id,
    title: id,
    placement: placement,
    data: id,
    status: status ?? ItemStatus.confirmed,
    acts: acts ?? ItemAct.values.toSet(),
  );
  BoardFacts<String> facts(List<BoardItem<String>> items, {int now = 0}) => BoardFacts(
    items: items,
    hours: OpenHours.same(const [1, 2, 3, 4, 5], from: 480, to: 1080),
    resourceHours: {
      'late': OpenHours.same(const [2], from: 1080, to: 1320),
    },
    zone: zone,
    now: zone.instantOf(day, now),
  );

  group('rules', () {
    final yoga = item('yoga', at(540, 600));

    test('a change knows what kind it is and how to take itself back', () {
      expect(BoardChange.of(yoga, at(600, 660)).kind, ChangeKind.move);
      expect(BoardChange.of(yoga, at(540, 660)).kind, ChangeKind.resize);
      expect(BoardChange.of(yoga, null).kind, ChangeKind.remove);
      expect(BoardChange<String>(after: at(540, 600)).kind, ChangeKind.create);
      final change = BoardChange.of(yoga, at(600, 660, on: 'b'));
      expect(change.changesResource, isTrue);
      expect((change.inverse.before, change.inverse.after), (at(600, 660, on: 'b'), at(540, 600)));
    });

    test('only what the item allows', () {
      Verdict of(Set<ItemAct> acts, Placement after) =>
          withinRights(BoardChange.of(item('x', at(540, 600), acts: acts), after), facts(const []));
      expect(of({ItemAct.move}, at(600, 660)), isA<Fits>());
      expect(of({ItemAct.move}, at(600, 690)), isA<Blocks>());
      expect(of({ItemAct.move}, at(600, 660, on: 'b')), isA<Blocks>());
      expect(of({ItemAct.reassign}, at(540, 600, on: 'b')), isA<Fits>());
      expect(of(const {}, at(600, 660)), isA<Blocks>());
    });

    test('a time is the same however the host writes it', () {
      DateTime here(DateTime time) => DateTime.fromMicrosecondsSinceEpoch(time.microsecondsSinceEpoch);
      final before = at(540, 600), after = at(540, 600, on: 'b');
      final mine = item(
        'mine',
        Placement(start: here(before.start), end: here(before.end), resourceId: 'a'),
        acts: {ItemAct.reassign},
      );
      expect(mine.start == before.start, isFalse, reason: 'one in UTC, one on the clock here');
      final change = BoardChange.of(mine, after);
      expect(withinRights(change, facts(const [])), isA<Fits>());
      expect(notInThePast(change, facts(const [], now: 570)), isA<Fits>(), reason: 'it runs already');
    });

    test('opening hours of the business, or of the resource where it has its own', () {
      Verdict of(Placement after) => withinOpenHours(BoardChange<String>(after: after), facts(const []));
      expect(of(at(480, 1080)), isA<Fits>());
      expect(of(at(1020, 1140)), isA<Blocks>());
      expect(of(at(1140, 1200, on: 'late')), isA<Fits>());
      expect(of(at(540, 600, of: Day.of(2026, 2, 7))), isA<Blocks>(), reason: 'a Saturday');
    });

    test('one at a time on a resource, called-off items aside', () {
      Verdict of(Placement after, {ItemStatus status = ItemStatus.confirmed}) =>
          oneAtATime(BoardChange.of(yoga, after), facts([yoga, item('pilates', at(660, 720), status: status)]));
      expect(of(at(600, 660)), isA<Fits>());
      expect(of(at(630, 690)), isA<Blocks>().having((b) => b.words, 'who is there', 'pilates'));
      expect(of(at(630, 690, on: 'b')), isA<Fits>());
      expect(of(at(630, 690), status: ItemStatus.cancelled), isA<Fits>());
    });

    test('nothing goes into the past, and what runs already may still end later', () {
      Verdict of(Placement after) => notInThePast(BoardChange.of(yoga, after), facts([yoga], now: 570));
      expect(of(at(560, 620)), isA<Blocks>());
      expect(of(at(540, 630)), isA<Fits>());
      expect(of(at(600, 660)), isA<Fits>());
    });

    test('the first rule that blocks decides, a warning waits for it', () {
      Verdict warn(BoardChange<String> c, BoardFacts<String> f) => const Warns(BoardIssue.other, 'Three people booked');
      final change = BoardChange.of(yoga, at(600, 610));
      expect(judge<String>(change, facts([yoga]), [warn, atLeastMinutes(15)]), isA<Blocks>());
      expect(judge<String>(change, facts([yoga]), [warn]), isA<Warns>());
      expect(judge<String>(change, facts([yoga]), const []), isA<Fits>());
    });
  });

  group('EditSession', () {
    final yoga = item('yoga', at(540, 600));
    late List<BoardChange<String>> sent;
    late ChangeResult<String> Function(BoardChange<String>) answer;
    late EditSession<String> session;

    setUp(() {
      sent = [];
      answer = (change) => Applied(undo: change.inverse);
      session = EditSession(
        apply: (change) async {
          sent.add(change);
          return answer(change);
        },
        facts: () => facts([yoga]),
        rules: [withinRights, withinOpenHours],
      );
    });

    Placement shownAt() => session.shown([yoga]).single.placement;

    test('a drop shows at once, before the host has answered', () async {
      session
        ..begin(yoga.placement, item: yoga)
        ..propose(at(600, 660));
      expect(session.verdict, isA<Fits>());
      final saving = session.commit();
      expect(shownAt(), at(600, 660));
      expect(session.isSaving('yoga'), isTrue);
      expect(session.begin(yoga.placement, item: yoga), isFalse, reason: 'it is on its way');
      await saving;
      expect(shownAt(), at(600, 660), reason: 'until the host shows it itself');
      session.settle([yoga]);
      expect(shownAt(), at(600, 660), reason: 'the page was drawn again with the data of before');
      session.settle([yoga.at(at(615, 675))]);
      expect(shownAt(), at(540, 600), reason: 'fresh data has the last word');
      expect(sent.single.kind, ChangeKind.move);
    });

    test('a refusal puts it back and keeps the reason', () async {
      answer = (_) => Refused(words: 'Mila teaches then', instead: at(660, 720));
      session
        ..begin(yoga.placement, item: yoga)
        ..propose(at(600, 660));
      await session.commit();
      expect(shownAt(), at(540, 600));
      final because = session.refusal!.because;
      expect((because.words, because.instead), ('Mila teaches then', at(660, 720)));
      expect(session.undoes, isNull);
      session.begin(yoga.placement, item: yoga);
      expect(session.refusal, isNull);
    });

    test('where the host fails, the item stands where it stood and the error goes on', () async {
      answer = (_) => throw StateError('no network');
      session
        ..begin(yoga.placement, item: yoga)
        ..propose(at(600, 660));
      await expectLater(session.commit(), throwsStateError);
      expect((shownAt(), session.refusal!.because.issue), (at(540, 600), BoardIssue.other));
      expect(session.begin(yoga.placement, item: yoga), isTrue, reason: 'it can be tried again');
    });

    test('a closed question says nothing', () async {
      answer = (_) => const Declined();
      session
        ..begin(yoga.placement, item: yoga)
        ..propose(at(600, 660));
      await session.commit();
      expect((shownAt(), session.refusal, session.undoes), (at(540, 600), null, null));
    });

    test('what the rules block is never sent', () async {
      session
        ..begin(yoga.placement, item: yoga)
        ..propose(at(1020, 1140));
      await session.commit();
      expect(sent, isEmpty);
      expect(session.refusal?.because.issue, BoardIssue.closed);
    });

    test('put down where it was, or cancelled, nothing happens', () async {
      session.begin(yoga.placement, item: yoga);
      await session.commit();
      session
        ..begin(yoga.placement, item: yoga)
        ..propose(at(600, 660))
        ..cancel();
      await session.commit();
      expect(sent, isEmpty);
      expect(session.inHand, isNull);
    });

    test('undo and redo go through the same door', () async {
      session
        ..begin(yoga.placement, item: yoga)
        ..propose(at(600, 660));
      await session.commit();
      await session.undo();
      session.settle([yoga]);
      expect(session.pending, isEmpty, reason: 'the data of before already says what the undo came back to');
      expect(shownAt(), at(540, 600));
      expect((session.undoes != null, session.canRedo), (false, true));
      await session.redo();
      expect(shownAt(), at(600, 660));
      expect([for (final change in sent) change.after], [at(600, 660), at(540, 600), at(600, 660)]);
      session
        ..begin(shownAt(), item: yoga)
        ..propose(at(660, 720));
      await session.commit();
      expect(session.canRedo, isFalse, reason: 'a new change ends the redo');
    });

    test('a new item is marked where it will stand while the host asks for the rest', () async {
      final gate = Completer<ChangeResult<String>>();
      session.apply = (_) => gate.future;
      session.begin(at(600, 660));
      final making = session.commit();
      expect(session.arriving, [at(600, 660)]);
      gate.complete(const Declined());
      await making;
      expect(session.arriving, isEmpty);
    });

    test('a removed item is gone at once and comes back when refused', () async {
      final gate = Completer<ChangeResult<String>>();
      session.apply = (_) => gate.future;
      final removing = session.remove(yoga);
      expect(session.shown([yoga]), isEmpty);
      gate.complete(const Refused(words: 'Two people are booked'));
      await removing;
      expect(session.shown([yoga]), hasLength(1));
    });

    test('an item called off where it stands is an answer too', () async {
      session
        ..begin(yoga.placement, item: yoga)
        ..propose(at(600, 660));
      await session.commit();
      final calledOff = item('yoga', yoga.placement, status: ItemStatus.cancelled);
      session.settle([calledOff]);
      expect(session.shown([calledOff]).single.placement, yoga.placement);
    });

    test('what the host did in a form is taken back like the rest', () async {
      session
        ..begin(yoga.placement, item: yoga)
        ..propose(at(600, 660));
      await session.commit();
      await session.undo();
      sent.clear();
      final back = BoardChange(item: yoga, before: at(660, 720), after: yoga.placement);
      session.made(back);
      expect(session.canRedo, isFalse, reason: 'it is a new change');
      expect(session.undoes, same(back));
      await session.undo();
      expect(sent.single, same(back));
    });

    test('in turn, each change starts from what the one before it left, also where that one failed', () async {
      final said = <String>[], answers = <String, Completer<ChangeResult<String>>>{};
      final apply = inTurn<String>((change) {
        said.add(change.item!.id);
        return (answers[change.item!.id] = Completer()).future;
      });
      final first = apply(BoardChange.of(item('a', at(540, 600)), at(600, 660)));
      final second = apply(BoardChange.of(item('b', at(540, 600)), at(600, 660)));
      final failed = expectLater(first, throwsStateError);
      await pumpEventQueue();
      expect(said, ['a'], reason: 'the second waits for the answer to the first');
      answers['a']!.completeError(StateError('no answer'));
      await failed;
      await pumpEventQueue();
      expect(said, ['a', 'b']);
      answers['b']!.complete(const Declined());
      expect(await second, isA<Declined<String>>());
    });

    test('forgotten, there is nothing to take back', () async {
      session
        ..begin(yoga.placement, item: yoga)
        ..propose(at(600, 660));
      await session.commit();
      session.forget();
      expect((session.undoes, session.canRedo), (null, false));
      await session.undo();
      expect(sent, hasLength(1));
    });
  });
}
