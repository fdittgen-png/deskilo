// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: in the Demo too, leaving the business writes one notice with the bookings still ahead, and keeps the bookings.
import 'package:deskilo/core/demo/data/me_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart' show demoFirstSpaceId;
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/member_left_seam.dart';
import 'package:deskilo/features/me/providers/me_providers.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/widgets/free_bookings_button.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('leaving twice writes one notice, and the bookings stay', () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);
    final me = fixture.workspaces.myMember.id, now = fixture.reservations.now();
    int ahead() => fixture.reservations.reservations
        .where((r) => r.memberId == me && r.status == ReservationStatus.reserved && r.startsAt.isAfter(now))
        .length;
    final before = ahead();
    final repository = container.read(meRepositoryProvider) as FakeMeRepository;
    await repository.leaveSpace(demoFirstSpaceId);
    await repository.leaveSpace(demoFirstSpaceId);
    final told = fixture.events.events.where((e) => e.type == EventType.memberLeft).toList();
    expect(told, hasLength(1));
    expect((told.single.subjectMemberId, told.single.payload['bookings'], told.single.status), (me, before, EventStatus.applied));
    expect(ahead(), before);
  });

  test('the line of the notice has the action that frees the bookings', () {
    final container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()));
    addTearDown(container.dispose);
    expect(container.read(memberLeftActionProvider)?.call('m', 'Tom'), isA<FreeBookingsButton>());
  });
}
