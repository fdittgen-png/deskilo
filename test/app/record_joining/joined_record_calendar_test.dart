// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The calendar of a day that is over: whoever booked under a record that was joined since keeps the name on the booking.
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/day_timeline.dart' show todayReservation;

void main() {
  test('a past booking of a joined record keeps its name, though the record is no longer listed', () async {
    const anna = Member(
      id: 'anna', workspaceId: 'ws-1', userId: 'user-anna', isAdmin: false, isOwner: false, status: MemberStatus.active,
    );
    final space = FakeWorkspaceRepository.withWorkspace()
      ..otherMembers.addAll([anna, anna.copyWith(id: 'gone', userId: '', joinedInto: 'anna')])
      ..memberNames = {'anna': 'Anna Berg', 'gone': 'Anna B.'};
    final container = ProviderContainer(overrides: standardTestOverrides(workspace: space).cast());
    addTearDown(container.dispose);
    container.listen(memberNamesProvider, (_, _) {});
    final booking = todayReservation(memberId: 'gone');
    expect([for (final m in await container.read(workspaceMembersProvider.future)) m.id], isNot(contains('gone')));
    expect((await container.read(memberNamesProvider.future))[booking.memberId], 'Anna B.');
  });
}
