// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo says how many records of a function stay stored from its own stores, by the rules of the server: a place
// rented out is no booking of a member, and a function whose records the Demo does not keep is not given a number.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the Demo counts its own records, the rented places apart from the bookings', () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    container.read(activeWorkspaceIdProvider.notifier).activate(demoFirstSpaceId);

    final counted = await container.read(featureRecordsReaderProvider).count(demoFirstSpaceId, {
      WorkspaceFeature.placeBooking,
      WorkspaceFeature.spaceRental,
      WorkspaceFeature.billingCustomers,
      WorkspaceFeature.purchases,
      WorkspaceFeature.sessions,
    });

    final bookings = await fixture.space(DemoSpaceKey.home).reservations.fetchAllForExport(demoFirstSpaceId);
    expect(counted[WorkspaceFeature.placeBooking], bookings.where((b) => !b.rented).length);
    expect(counted[WorkspaceFeature.spaceRental] ?? 0, bookings.where((b) => b.rented).length);
    expect(counted[WorkspaceFeature.billingCustomers], greaterThan(0));
    expect(counted, isNot(contains(WorkspaceFeature.sessions)), reason: 'the Demo keeps no number of its classes');
  });
}
