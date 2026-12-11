// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4859 -- a space's members hold their member numbers, as the server gives each one when they join
// (`member_number := next_document_number(ws, 'member')`, 0192): drawn from the space's members series in the order
// they joined, so the series page's next member number follows the last member's.
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../data/demo_money.dart';
import '../data/workspace_repository.dart';

/// Numbers every member of [workspaces] from [money]'s members series (the one draw, [demoDrawNumber]), the earliest
/// to join first. Run once, when the space is seeded: a number a member already carries (a twin copies its home's
/// members) is the other space's, so each member is numbered again in this space's own series.
void numberDemoMembers(FakeWorkspaceRepository workspaces, DemoMoney money) {
  final everybody = [workspaces.myMember, ...workspaces.otherMembers];
  final order = [for (var i = 0; i < everybody.length; i++) i]
    ..sort((a, b) {
      final at = _joined(everybody[a]).compareTo(_joined(everybody[b]));
      return at != 0 ? at : a.compareTo(b);
    });
  final numbers = <String, String>{
    for (final i in order) everybody[i].id: demoDrawNumber(money, NumberJournal.member.wire),
  };
  Member numbered(Member m) => m.copyWith(memberNumber: numbers[m.id] ?? m.memberNumber);
  workspaces.myMember = numbered(workspaces.myMember);
  for (var i = 0; i < workspaces.otherMembers.length; i++) {
    workspaces.otherMembers[i] = numbered(workspaces.otherMembers[i]);
  }
}

/// When [m] joined; a member whose day is unknown counts as one of the first (the cast the space began with).
DateTime _joined(Member m) => m.joinedAt ?? DateTime.utc(0);
