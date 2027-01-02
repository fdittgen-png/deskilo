// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which pause a member reads in their own finances: the one that holds or comes next, with its end.
import 'package:deskilo/features/money/presentation/widgets/membership_pause_notice.dart';
import 'package:deskilo/features/workspace/domain/member_term_change.dart';
import 'package:flutter_test/flutter_test.dart';

/// A change of the status of [member] to [to] on [day] of January 2027.
MemberTermChange _change(String to, int day, {String member = 'm1', MemberTermState state = MemberTermState.applied}) =>
    MemberTermChange(
      id: '$member-$to-$day',
      memberId: member,
      kind: MemberTermKind.status,
      dueOn: DateTime(2027, 1, day),
      state: state,
      toStatus: to,
    );

void main() {
  final today = DateTime(2027, 1, 10);

  test('a pause with an end, one without, one that is over and one of somebody else', () {
    expect(
      membershipPauseOf('m1', [_change('active', 20, state: MemberTermState.scheduled), _change('paused', 5)], today),
      (from: DateTime(2027, 1, 5), until: DateTime(2027, 1, 20)),
    );
    expect(membershipPauseOf('m1', [_change('paused', 5)], today), (from: DateTime(2027, 1, 5), until: null));
    expect(membershipPauseOf('m1', [_change('paused', 2), _change('active', 8)], today), isNull);
    expect(membershipPauseOf('m1', [_change('paused', 5, member: 'm2')], today), isNull);
  });

  test('a pause that waits for a decision or was refused is none', () {
    for (final state in [MemberTermState.pending, MemberTermState.refused, MemberTermState.cancelled]) {
      expect(membershipPauseOf('m1', [_change('paused', 5, state: state)], today), isNull);
    }
  });
}
