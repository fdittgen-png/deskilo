// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The leases and the rented rooms while the app is being filmed: their pages name an invented lessor, the one of the
// supplier's own page, and what is saved or matched from them goes to the true supplier.
import 'dart:async';

import 'package:deskilo/core/demo/data/lease_commitment_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/ui/async_read_body.dart' show ReadFailureBanner;
import 'package:deskilo/features/money/domain/lease_commitment.dart';
import 'package:deskilo/features/money/domain/lease_use.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/room_rental.dart';
import 'package:deskilo/features/money/presentation/widgets/lease_match_dialog.dart';
import 'package:deskilo/features/money/presentation/widgets/premises_lease_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/rented_rooms_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/setup_purchase_side_step.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/room_rental_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';

/// The true name of the lessor.
const _lessor = 'Bailleur Vrai';

/// One lease and one rented room of the supplier [supplier], each read waiting for [gate] while there is one; what is
/// saved is kept.
class _Premises implements PremisesLeaseRepository, RoomRentalRepository {
  _Premises(this.supplier);

  final String supplier;

  /// Not asked for here.
  @override
  Future<LeaseUse> placesUse(String workspaceId, String leaseId, {required DateTime on}) => throw UnimplementedError();

  /// Holds the next reads back until it completes; completed with an error, they fail with it.
  Completer<void>? gate;

  /// The supplier each saved lease and rental was sent for.
  final savedFor = <String>[];

  PremisesLease get _lease => PremisesLease(
    id: 'l',
    revision: 1,
    supplierId: supplier,
    supplierName: _lessor,
    premises: 'Rear building',
    startsOn: DateTime(2026),
    status: LeaseStatus.active,
  );

  RoomRental get _rental => RoomRental(
    id: 'r',
    revision: 1,
    officeId: 'o',
    officeName: 'Studio',
    supplierId: supplier,
    supplierName: _lessor,
    availableFrom: DateTime(2026),
    status: RoomRentalStatus.active,
    costCents: 50000,
    currency: 'EUR',
    audienceAll: true,
  );

  @override
  Future<List<PremisesLease>> fetchLeases(String workspaceId) async {
    await gate?.future;
    return [_lease];
  }

  @override
  Future<PremisesLease> saveLease(String workspaceId, LeaseDraft draft) async {
    savedFor.add(draft.supplierId);
    return _lease;
  }

  @override
  Future<RoomRentalsOverview> fetchOverview(String workspaceId) async {
    await gate?.future;
    return RoomRentalsOverview(
      rentals: [_rental],
      rooms: const [RentableRoom(officeId: 'o', name: 'Studio', levelName: 'Ground', rented: true)],
    );
  }

  @override
  Future<List<RoomPlan>> fetchPlans(String workspaceId) async => const [];

  @override
  Future<RoomRental> saveRental(String workspaceId, RoomRentalCommand command) async {
    savedFor.add(command.supplierId);
    return _rental;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Keeps what a rent was matched with.
class _Commitments extends FakeLeaseCommitmentRepository {
  _Commitments() : super({});

  final matched = <CommitmentMatchCommand>[];

  @override
  Future<void> matchCommitments(String workspaceId, CommitmentMatchCommand command) async => matched.add(command);
}

/// The lessor's bill of one month's rent.
PurchaseDetail _bill(String supplier) => PurchaseDetail(
  summary: PurchaseSummary(
    id: 'b',
    kind: PurchaseKind.bill,
    state: PurchaseState.approved,
    category: 'Rent',
    reference: 'B-1',
    currency: 'EUR',
    grossCents: 12000,
    supplierId: supplier,
  ),
  revision: 1,
  lines: const [PurchaseLine(lineNo: 1, description: 'Rent', grossCents: 12000)],
  sources: const [],
  supplierName: _lessor,
);

/// The business of a test, and the page's own switch for the filming.
typedef _Opened = ({_Premises premises, RecordingOverride filming, String supplier});

/// Opens the page [pageOf] makes over a business whose lessor is a member as well.
Future<_Opened> _open(
  WidgetTester tester,
  Widget Function(String supplier) pageOf, {
  required bool filmed,
  FakePurchaseRepository? purchases,
  _Commitments? commitments,
}) async {
  final suppliers = FakeSupplierRepository();
  final supplier = await suppliers.save('ws', const SupplierDraft(name: _lessor));
  suppliers.partyMembers[supplier] = 'member-7';
  final premises = _Premises(supplier);
  final filming = recordingSwitch(start: filmed);
  await pumpApp(
    tester,
    Scaffold(body: SingleChildScrollView(child: pageOf(supplier))),
    size: const Size(1200, 2000),
    overrides: [
      filming.override,
      premisesLeaseRepositoryProvider.overrideWithValue(premises),
      roomRentalRepositoryProvider.overrideWithValue(premises),
      supplierRepositoryProvider.overrideWithValue(suppliers),
      if (purchases != null) purchaseRepositoryProvider.overrideWithValue(purchases),
      if (commitments != null) leaseCommitmentRepositoryProvider.overrideWithValue(commitments),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases, WorkspaceFeature.externalRooms}),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.managePurchases}),
    ],
  );
  await _settle(tester);
  return (premises: premises, filming: filming, supplier: supplier);
}

/// The leases, the rented rooms and the setup's list of leases.
const _leases = PremisesLeaseView(workspaceId: 'ws', currencyCode: 'EUR', canManage: true);
const _rooms = RentedRoomsView(workspaceId: 'ws');
const _step = SizedBox(
  height: 900,
  child: SetupPurchaseSideStep(stepId: 'lease', workspaceId: 'ws', currencyCode: 'EUR', held: {}),
);

/// Lets the reads of a page answer.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Taps what has [key] and lets the page answer.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

/// Switches filming [on] or off below the page and lets it answer.
Future<void> _turn(WidgetTester tester, _Opened o, {required bool on}) async {
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first), listen: false);
  container.read(o.filming.filming.notifier).turn(on: on);
  await _settle(tester);
}

void main() {
  /// The name the lessor's own page shows.
  final shown = recordingName('member-7', _lessor);

  testWidgets('the leases name the invented lessor of the supplier page, and a saved lease goes to the true one', (
    tester,
  ) async {
    final o = await _open(tester, (_) => _leases, filmed: true);
    expect(find.textContaining(_lessor), findsNothing);
    expect(find.textContaining(shown), findsOneWidget);

    await _tap(tester, 'lease-edit-l');
    expect(find.textContaining(_lessor), findsNothing);
    await _tap(tester, 'lease-save');
    expect(o.premises.savedFor, [o.supplier]);
  });

  testWidgets('the rented rooms name the invented lessor, and a saved rental goes to the true one', (tester) async {
    final o = await _open(tester, (_) => _rooms, filmed: true);
    expect(find.textContaining(_lessor), findsNothing);
    expect(find.textContaining(shown), findsOneWidget);

    await _tap(tester, 'room-edit-o');
    expect(find.textContaining(_lessor), findsNothing);
    await _tap(tester, 'room-rent-save');
    expect(o.premises.savedFor, [o.supplier]);
  });

  for (final (name, page) in [('leases', _leases), ('rented rooms', _rooms), ('leases of the setup', _step)]) {
    testWidgets('the page of the $name drops the lessor of before when filming starts or ends', (tester) async {
      final o = await _open(tester, (_) => page, filmed: false);
      expect(find.textContaining(_lessor), findsOneWidget);

      final gate = o.premises.gate = Completer<void>();
      await _turn(tester, o, on: true);
      expect(find.textContaining(_lessor), findsNothing, reason: 'while it reads');
      gate.completeError(StateError('no answer'));
      await _settle(tester);
      expect(find.textContaining(_lessor), findsNothing, reason: 'after the failure');
      expect(find.byType(ReadFailureBanner), findsOneWidget);

      o.premises.gate = null;
      await tester.tap(find.descendant(of: find.byType(ReadFailureBanner), matching: find.byType(TextButton)));
      await _settle(tester);
      expect(find.textContaining(shown), findsOneWidget);

      final last = o.premises.gate = Completer<void>();
      await _turn(tester, o, on: false);
      expect(find.textContaining(shown), findsNothing, reason: 'filming ended, while it reads');
      last.complete();
      await _settle(tester);
      expect(find.textContaining(_lessor), findsOneWidget);
    });
  }

  testWidgets('a rent is matched with the bill of the true lessor', (tester) async {
    final commitments = _Commitments();
    final purchases = FakePurchaseRepository();
    final o = await _open(
      tester,
      (supplier) => Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open-match'),
          onPressed: () => showLeaseMatchDialog(
            context,
            'ws',
            CommitmentOccurrence(id: 'c', dueOn: DateTime(2026, 12), expectedCents: 12000, matchedCents: 0),
            'EUR',
            lessorSupplierId: supplier,
          ),
          child: const Text('match'),
        ),
      ),
      filmed: true,
      purchases: purchases,
      commitments: commitments,
    );
    purchases.add(_bill(o.supplier));
    await _tap(tester, 'open-match');
    await _tap(tester, 'match-bill');
    await tester.tap(find.textContaining('B-1').last);
    await _settle(tester);
    expect(find.textContaining(_lessor), findsNothing);
    expect(find.textContaining(shown), findsOneWidget);
    await _tap(tester, 'match-save');
    expect(commitments.matched.single.purchaseId, 'b');
  });
}
