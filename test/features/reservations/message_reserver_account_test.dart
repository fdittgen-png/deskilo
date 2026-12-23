// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever finds a seat taken may write to its holder, but not to a person
// without an account: nobody would read it.
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/widgets/message_reserver.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

void main() {
  for (final (userId, offered) in [('user-2', true), ('', false)]) {
    testWidgets('a holder ${userId.isEmpty ? 'without' : 'with'} an account is ${offered ? '' : 'not '}offered a message',
        (tester) async {
      final workspace = FakeWorkspaceRepository.withWorkspace()
        ..otherMembers.add(
          Member(
            id: 'member-2',
            workspaceId: 'ws-1',
            userId: userId,
            isAdmin: false,
            isOwner: false,
            status: MemberStatus.active,
          ),
        );
      final held = Reservation(
        id: 'r-1',
        workspaceId: 'ws-1',
        seatId: 'seat-1',
        memberId: 'member-2',
        startsAt: kTestNow,
        endsAt: kTestNow.add(const Duration(hours: 2)),
        status: ReservationStatus.checkedIn,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: standardTestOverrides(workspace: workspace),
          child: Consumer(
            builder: (context, ref, _) {
              ref
                ..watch(workspaceMembersProvider)
                ..watch(myMemberProvider)
                ..watch(enabledFeaturesSyncProvider);
              return Text(canMessageReserver(ref, held) ? 'yes' : 'no', textDirection: TextDirection.ltr);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(offered ? 'yes' : 'no'), findsOneWidget);
    });
  }
}
