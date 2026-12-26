// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A place reserved for a project, as the Demo's own rules answer it.
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/seed/demo_member_time_seed.dart';
import 'package:deskilo/features/projects/application/project_refusal.dart';
import 'package:deskilo/features/projects/domain/member_time.dart';
import 'package:deskilo/features/projects/domain/project_booking.dart';
import 'package:deskilo/features/projects/providers/member_time_providers.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = 'ws-1', _waiting = 'demo-room-request';

/// Bruno puts a booking of his on the open house: one event, also when he asks twice, that says when the booking is
/// cancelled and can be taken out while the booking stays. The room that waits for a decision is refused until Ada accepts.
Future<bool> bookedEventJourney() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fixture = DemoFixture.build()..becomePersona(DemoPersona.member);
  final c = ProviderContainer(overrides: demoOverrides(fixture));
  try {
    c
      ..listen(myPermissionsProvider, (_, _) {})
      ..listen(enabledFeaturesSyncProvider, (_, _) {})
      ..listen(myMemberProvider, (_, _) {})
      ..listen(memberTimeProvider(_ws), (_, _) {});
    await c.read(currentWorkspaceProvider.future);
    final me = (await c.read(myMemberProvider.future))!.id;
    await Future<void>.delayed(Duration.zero);

    /// The rows of Bruno's bookings, whatever became of them.
    Iterable<Reservation> bookings() => fixture.reservations.reservations.where((r) => r.memberId == me);

    /// Asks for an event of the booking [id].
    Future<void> file(String id) =>
        c.read(projectActionsProvider).addBooked(_ws, project: demoOpenHouseId, reservation: id, place: 'Desk');

    /// The events of the booking [id] as Bruno reads them now.
    Future<List<MemberTask>> read(String id) async {
      c.invalidate(memberTimeProvider(_ws));
      return [
        for (final t in (await c.read(memberTimeProvider(_ws).future)).tasks)
          if (t.booking?.id == id) t,
      ];
    }

    final own = bookings()
        .where((r) => r.status == ReservationStatus.reserved && r.id != _waiting)
        .where((r) => r.startsAt.isAfter(demoSeedNow))
        .reduce((a, b) => b.startsAt.isBefore(a.startsAt) ? b : a);
    final made = bookings().length;
    await file(own.id);
    await file(own.id);
    final once = await read(own.id);

    ProjectBookingRefusal? refusal;
    try {
      await file(_waiting);
    } on Object catch (e) {
      refusal = ProjectBookingRefusal.of(e);
    }
    fixture.becomePersona(DemoPersona.owner);
    await fixture.events.respond('$_waiting-event', accept: true);
    fixture.becomePersona(DemoPersona.member);
    await file(_waiting);
    final stands = await read(_waiting);

    await c.read(memberTimeActionsProvider).removeTask(_ws, stands.single);
    final taken = await read(_waiting);
    await fixture.reservations.cancel(own.id);
    final cancelled = await read(own.id);
    return once.length == 1 &&
        once.single.removable &&
        refusal == ProjectBookingRefusal.undecided &&
        taken.isEmpty &&
        bookings().any((r) => r.id == _waiting && r.isActive) &&
        cancelled.single.booking!.state == ProjectBookingState.cancelled &&
        bookings().length == made;
  } finally {
    c.dispose();
  }
}
