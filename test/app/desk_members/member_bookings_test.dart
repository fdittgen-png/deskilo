// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bookings of a member, as the desk reads them: each line with its day and its hours on the clock of the business, and
// with its state in words, so that a cancelled booking does not read like one that is still to come. Every instant is in
// UTC, the business is in Paris.
import 'package:deskilo/app/desk_members/member_desk_providers.dart';
import 'package:deskilo/app/desk_members/member_record.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

void main() {
  tearDown(WorkspaceTime.reset);

  for (final (name, month, offset) in [('January', 1, 1), ('July', 7, 2)]) {
    /// A booking [id] on the 14th, from half past one to five in Paris.
    Reservation booked(String id, ReservationStatus status, {int lastDay = 14}) => Reservation(
      id: id,
      workspaceId: 'ws-1',
      seatId: 'seat-1',
      memberId: 'member-2',
      startsAt: DateTime.utc(2026, month, 14, 13 - offset, 30),
      endsAt: DateTime.utc(2026, month, lastDay, 17 - offset),
      status: status,
    );

    testWidgets('$name: a line says the hours and the state', (tester) async {
      final workspace = FakeWorkspaceRepository.withWorkspace();
      workspace.otherMembers.add(
        workspace.myMember.copyWith(id: 'member-2', userId: 'user-2', isAdmin: false, isOwner: false),
      );
      await pumpApp(
        tester,
        const MemberRecord(memberId: 'member-2'),
        locale: const Locale('fr'),
        size: const Size(900, 1000),
        overrides: [
          ...standardTestOverrides(workspace: workspace),
          membersVisitsProvider.overrideWithValue((
            since: DateTime(2026, month),
            reservations: [
              booked('res-gone', ReservationStatus.cancelled),
              booked('res-long', ReservationStatus.reserved, lastDay: 15),
            ],
          )),
        ],
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('member-tab-bookings')));
      await tester.pumpAndSettle();
      // the app put the zone of its own business in place; this one is in Paris
      WorkspaceTime.install('Europe/Paris');
      tester.element(find.byKey(const ValueKey('member-bookings'))).visitAncestorElements((e) {
        e.markNeedsBuild();
        return e.widget is! MemberRecord;
      });
      await tester.pumpAndSettle();

      Finder line(String id, String text) =>
          find.descendant(of: find.byKey(ValueKey('member-booking-$id')), matching: find.textContaining(text));
      expect(line('res-gone', '13:30–17:00'), findsOneWidget);
      expect(line('res-gone', 'annulée'), findsOneWidget);
      expect(line('res-long', 'réservée'), findsOneWidget);
      expect(line('res-long', '15'), findsOneWidget);
    });
  }
}
