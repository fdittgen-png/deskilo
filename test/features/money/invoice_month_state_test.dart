// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4948 -- who goes into the month's run: only a customer whose own check
// answered and who needs no fix. A check still running, a check that failed,
// a blocked customer and a late answer of an older read never put anyone in,
// and no read undoes the person's own untick.
import 'package:deskilo/features/money/application/issue_month_readiness.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_month_state.dart';
import 'package:flutter_test/flutter_test.dart';

const _blocked = ReadinessMissing(['buyer_address']);

void main() {
  MonthFlowState flow() => MonthFlowState(['anna', 'ben']);

  void answer(MonthFlowState s, String id, LineReadiness r) =>
      s.readinessArrived(id, r, read: s.readingAgain([id]));

  test('nobody is in the run before their check answers', () {
    final s = flow()..readingAgain(['anna', 'ben']);
    expect(s.selected, isEmpty);
    expect(s.uncheckedCount, 2);
    expect(s.isChecking('anna'), isTrue);
    s.toggle('anna', on: true);
    expect(
      s.selected,
      isEmpty,
      reason: 'a row not checked yet cannot be ticked',
    );
  });

  test('the run is exactly the wanted customers whose check answered', () {
    final s = flow();
    answer(s, 'anna', const ReadinessReady());
    answer(s, 'ben', const ReadinessReady());
    expect(s.selected, {'anna', 'ben'});
    s.toggle('ben', on: false);
    expect(s.selected, {'anna'});
    expect(s.uncheckedCount, 0);
  });

  test(
    'a gap of the business alone leaves the customer checked and choosable',
    () {
      final s = flow();
      answer(s, 'anna', const ReadinessMissing(['seller_address']));
      expect(s.isEligible('anna'), isTrue);
      expect(s.isSelected('anna'), isTrue);
    },
  );

  test('blocked, then a check that fails: never rejoins', () {
    final s = flow();
    answer(s, 'anna', const ReadinessReady());
    answer(s, 'ben', _blocked);
    expect(s.isSelected('ben'), isFalse);
    answer(s, 'ben', const ReadinessUnknown());
    expect(s.isSelected('ben'), isFalse);
    expect(s.isUnchecked('ben'), isTrue);
    expect(s.uncheckedCount, 1);
  });

  test('blocked, then repaired: back in the run as first chosen', () {
    final s = flow();
    answer(s, 'ben', _blocked);
    answer(s, 'ben', const ReadinessReady());
    expect(s.isSelected('ben'), isTrue);
  });

  test('deliberately unticked, blocked, then repaired: stays out', () {
    final s = flow();
    answer(s, 'ben', const ReadinessReady());
    s.toggle('ben', on: false);
    answer(s, 'ben', _blocked);
    answer(s, 'ben', const ReadinessReady());
    expect(s.isSelected('ben'), isFalse);
  });

  test('a late answer of an older read is dropped', () {
    final s = flow();
    final old = s.readingAgain(['ben']);
    final now = s.readingAgain(['ben']);
    s
      ..readinessArrived('ben', _blocked, read: now)
      ..readinessArrived('ben', const ReadinessReady(), read: old);
    expect(s.needsFix('ben'), isTrue);
    expect(s.isSelected('ben'), isFalse);
  });

  test('a customer without a name is never in the run', () {
    final s = flow()..unnamedAre({'anna'});
    answer(s, 'anna', const ReadinessReady());
    expect(s.isSelected('anna'), isFalse);
    s.toggle('anna', on: true);
    expect(s.isSelected('anna'), isFalse);
  });

  test('select all takes every checked customer, then none', () {
    final s = flow();
    answer(s, 'anna', const ReadinessReady());
    s
      ..readingAgain(['ben'])
      ..toggle('anna', on: false)
      ..toggleAll(['anna', 'ben']);
    expect(s.selected, {'anna'}, reason: 'Ben is not checked yet');
    s.toggleAll(['anna', 'ben']);
    expect(s.selected, isEmpty);
  });
}
