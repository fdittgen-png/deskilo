// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1247 — the ranking is the design, so it is the thing to pin.
//
// `docs/ux/DECISION_SURFACE.md` ranks by what the DELAY COSTS, never by
// recency. That ordering is the whole argument of the surface: an
// administrator's entry point should be a list of decisions, and the
// order is what makes it a list rather than a pile.
//
// These run on pure Dart, so the order can be argued with in review
// without pumping a screen — and so a later screen cannot quietly
// reorder it.
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 9, 19, 12);

Attention _item(AttentionKind kind, {int daysWaiting = 0, int count = 1}) =>
    Attention(
      kind: kind,
      subject: kind.name,
      action: AttentionAction.decide,
      waitingSince: _now.subtract(Duration(days: daysWaiting)),
      count: count,
    );

void main() {
  test('money that leaves comes before a person waiting, and so on down', () {
    // Deliberately handed in backwards: if the sort did nothing, this
    // test would pass on the input order, which is the mistake worth
    // not making.
    final ranked = rankAttention([
      _item(AttentionKind.configuration),
      _item(AttentionKind.instance),
      _item(AttentionKind.month),
      _item(AttentionKind.work),
      _item(AttentionKind.person),
      _item(AttentionKind.money),
    ]);

    expect(
      ranked.map((a) => a.kind),
      [
        AttentionKind.money,
        AttentionKind.person,
        AttentionKind.work,
        AttentionKind.month,
        AttentionKind.instance,
        AttentionKind.configuration,
      ],
      reason:
          'by what the delay costs: cash, then somebody blocked on '
          'an answer, then work that waits, then a month that closes, then '
          'the instance, then '
          'configuration that is not doing what it says',
    );
  });

  test('within a rank the oldest is first', () {
    final ranked = rankAttention([
      _item(AttentionKind.person),
      _item(AttentionKind.person, daysWaiting: 3),
      _item(AttentionKind.person, daysWaiting: 1),
    ]);

    expect(
      ranked.map((a) => _now.difference(a.waitingSince!).inDays),
      [3, 1, 0],
      reason:
          'a request that has waited three days outranks one that '
          'arrived this morning — and "since when" is the only part of '
          'the ranking a reader can check for themselves',
    );
  });

  test('cost beats age: a reminder due today outranks a week-old '
      'configuration warning', () {
    final ranked = rankAttention([
      _item(AttentionKind.configuration, daysWaiting: 7),
      _item(AttentionKind.money),
    ]);

    expect(
      ranked.first.kind,
      AttentionKind.money,
      reason:
          'never by recency — that is what the document says and '
          'it is the easy thing to get wrong',
    );
  });

  test('the order is stable, so equal lines do not shuffle', () {
    final ranked = rankAttention([
      _item(AttentionKind.money),
      _item(AttentionKind.money, count: 2),
      _item(AttentionKind.money, count: 3),
    ]);

    expect(
      ranked.map((a) => a.count),
      [1, 2, 3],
      reason:
          'a list that reorders itself between builds is a list '
          'nobody can learn',
    );
  });

  test('one line stands for its whole decision', () {
    // *issue for 7 members* is one decision and one line — not seven.
    final one = _item(AttentionKind.month, count: 7);
    expect(one.count, 7);
    expect(rankAttention([one]), hasLength(1));
  });

  test('every kind the document lists has a rank', () {
    // The enum IS the ranking, so a signal added to the design without
    // a place in the order fails here rather than landing at the end by
    // accident.
    expect(AttentionKind.values, hasLength(8));
    expect(AttentionKind.values.take(2), [AttentionKind.money, AttentionKind.moneyIn]);
    expect(AttentionKind.values.last, AttentionKind.yours);
  });

  test('the person\'s own work comes last, after everything the business '
      'waits on, however long it has waited and whenever it is due', () {
    final mine = Attention(
      kind: AttentionKind.yours,
      subject: 'myDocuments',
      action: AttentionAction.payMyDocuments,
      waitingSince: _now.subtract(const Duration(days: 60)),
      dueOn: _now.subtract(const Duration(days: 30)),
    );
    final ranked = rankAttention([
      mine,
      _item(AttentionKind.configuration),
      _item(AttentionKind.money),
    ]);
    expect(ranked.map((a) => a.kind), [
      AttentionKind.money,
      AttentionKind.configuration,
      AttentionKind.yours,
    ]);
  });

  test('within a rank a line past its due day comes first, then by due day, '
      'then the oldest wait', () {
    Attention due(String subject, {int? inDays, int daysWaiting = 0}) =>
        Attention(
          kind: AttentionKind.person,
          subject: subject,
          action: AttentionAction.decide,
          waitingSince: _now.subtract(Duration(days: daysWaiting)),
          dueOn: inDays == null ? null : _now.add(Duration(days: inDays)),
        );
    final ranked = rankAttention([
      due('no due day, waited long', daysWaiting: 9),
      due('due in a week', inDays: 7),
      due('past due', inDays: -2),
      due('due tomorrow', inDays: 1),
    ]);
    expect(ranked.map((a) => a.subject), [
      'past due',
      'due tomorrow',
      'due in a week',
      'no due day, waited long',
    ]);
  });

  test('work that waits comes after a person waiting and before a month '
      'that closes, however long each has waited', () {
    final ranked = rankAttention([
      _item(AttentionKind.month, daysWaiting: 30),
      _item(AttentionKind.work, daysWaiting: 1),
      _item(AttentionKind.person),
    ]);
    expect(ranked.map((a) => a.kind), [
      AttentionKind.person,
      AttentionKind.work,
      AttentionKind.month,
    ]);
  });

  test('inside work that waits: a count past its due day first, then by due '
      'day, then the oldest wait, and a line with no due day last', () {
    Attention work(String subject, {int? dueIn, int daysWaiting = 0}) =>
        Attention(
          kind: AttentionKind.work,
          subject: subject,
          action: AttentionAction.reorderStock,
          waitingSince: _now.subtract(Duration(days: daysWaiting)),
          dueOn: dueIn == null ? null : _now.add(Duration(days: dueIn)),
        );
    final ranked = rankAttention([
      work('goods low for a month', daysWaiting: 30),
      work('transfer loaded yesterday', daysWaiting: 1),
      work('count due in three days', dueIn: 3),
      work('count overdue', dueIn: -1),
    ]);
    expect(ranked.map((a) => a.subject), [
      'count overdue',
      'count due in three days',
      'goods low for a month',
      'transfer loaded yesterday',
    ]);
  });

  test('a line whose age is not known comes after those whose age is', () {
    final ranked = rankAttention([
      const Attention(
        kind: AttentionKind.configuration,
        subject: 'unknown',
        action: AttentionAction.unblock,
      ),
      _item(AttentionKind.configuration, daysWaiting: 1),
    ]);
    expect(ranked.map((a) => a.subject), ['configuration', 'unknown']);
  });

  test('a part that could not be read heads the list', () {
    final ranked = rankAttention([
      _item(AttentionKind.money),
      const Attention.unread('members'),
    ]);
    expect(ranked.first.action, AttentionAction.retryRead);
  });
}
