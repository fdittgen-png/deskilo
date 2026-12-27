// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app tells the feature take_on about the records of each kind: what they are called, their numbers for a file
// to keep, and where they open.
import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/app/take_on_wiring.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/from_file_page.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/people/same_person.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/take_on/domain/take_on_failure.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/domain/take_on_workbook.dart';
import 'package:deskilo/features/take_on/providers/take_on_record_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A registry of two parts, which hears how often it is asked.
class _Registry extends Fake implements StockRegistry {
  int asked = 0;

  static StockRegistryRow _row(String id, String? barcode, {String? variantId}) => StockRegistryRow(
    itemId: id,
    itemName: id,
    unit: 'piece',
    onHand: ExactQuantity.zero,
    barcode: barcode,
    variantId: variantId,
  );

  @override
  Future<StockPage<StockRegistryRow>> page(
    String workspaceId, {
    String? placeId,
    bool noHome = false,
    int limit = 50,
    StockCursor? after,
  }) async {
    asked++;
    return after == null
        ? StockPage(
            rows: [
              _row('chair', '4711'),
              _row('chair', '4712', variantId: 'red'),
            ],
            complete: false,
            next: const {'n': 1},
          )
        : StockPage(rows: [_row('desk', '4713')], complete: true);
  }
}

void main() {
  /// The scope of whoever holds [held], with a supplier and the items of [registry].
  ProviderContainer scope(_Registry registry, {Set<WorkspacePermission>? held, bool unread = false}) {
    final container = ProviderContainer(
      overrides: [
        ...takeOnFromApp,
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
        ),
        myPermissionsProvider.overrideWithValue(held ?? WorkspacePermission.values.toSet()),
        suppliersProvider('w').overrideWith(
          (ref) async => unread
              ? throw const TransportFailure('gone')
              : [const Supplier(id: 's1', number: 'S-7', name: 'Papier AG')],
        ),
        stockItemsProvider('w').overrideWith(
          (ref) async => const [
            StockItem(id: 'chair', name: 'Chair', unit: 'piece'),
            StockItem(id: 'desk', name: 'Desk', unit: 'piece'),
            StockItem(id: 'lamp', name: 'Lamp', unit: 'piece', active: false),
          ],
        ),
        stockRegistryProvider.overrideWithValue(registry),
      ],
      retry: (_, _) => null,
    );
    addTearDown(container.dispose);
    return container;
  }

  /// The records of [kind] as [container] tells them.
  Future<Map<String, TakeOnRecord>> records(ProviderContainer container, TakeOnKind kind, {bool numbered = true}) {
    final read = container.listen(
      takeOnRecordsProvider((workspaceId: 'w', kind: kind, numbered: numbered)).future,
      (_, _) {},
    );
    addTearDown(read.close);
    return read.read();
  }

  test('a supplier has its number, an item the barcode of the registry, a movement nothing', () async {
    final registry = _Registry();
    final container = scope(registry);
    expect(await records(container, TakeOnKind.suppliers), {'s1': (number: 'S-7', name: 'Papier AG')});
    expect(
      await records(container, TakeOnKind.items, numbered: false),
      containsPair('desk', (number: '', name: 'Desk')),
    );
    expect(registry.asked, 0, reason: 'the page needs no barcode');
    expect(await records(container, TakeOnKind.items), {
      'chair': (number: '4711', name: 'Chair'),
      'desk': (number: '4713', name: 'Desk'),
      'lamp': (number: '', name: 'Lamp'),
    });
    expect(registry.asked, 2);
    expect(await records(container, TakeOnKind.stock), isEmpty);
  });

  test('a list that cannot be read fails as every read of a file does', () async {
    await expectLater(
      records(scope(_Registry(), unread: true), TakeOnKind.suppliers),
      throwsA(isA<TakeOnNotReached>()),
    );
  });

  test('each kind opens on its own page, and only for whoever may bring it', () {
    final all = scope(_Registry());
    String? page(ProviderContainer container, TakeOnKind kind) =>
        container.read(takeOnRecordPageProvider(kind))?.call('a b');
    expect(page(all, TakeOnKind.customers), Routes.moneyCustomer('a b'));
    expect(page(all, TakeOnKind.suppliers), '/money/suppliers/a%20b');
    expect(page(all, TakeOnKind.items), '/stock/items/a%20b');
    expect(page(all, TakeOnKind.stock), Routes.stockMovement('a b'));
    final some = scope(_Registry(), held: {WorkspacePermission.manageBillingCustomers});
    expect([for (final kind in TakeOnKind.values) page(some, kind) != null], [true, false, false, false]);
  });

  test('whoever a line resembles opens on the page of their kind, a contact on the one they belong to', () {
    List<String?> ways(Set<WorkspacePermission>? held) {
      final page = (held == null ? scope(_Registry()) : scope(_Registry(), held: held)).read(takeOnRemarkPageProvider);
      return [for (final kind in PersonHitKind.values) page(PersonHit(kind: kind, id: 'a b', name: 'A', ofId: 'c'))];
    }

    final [customer, member, supplier] = [Routes.moneyCustomer('a b'), Routes.member('a b'), '/money/suppliers/a%20b'];
    final [ofCustomer, ofSupplier] = [Routes.moneyCustomer('c'), '/money/suppliers/c'];
    expect(ways(null), [customer, member, member, member, null, supplier, ofCustomer, ofSupplier]);
    expect(ways({WorkspacePermission.manageBillingCustomers}), [
      customer, member, member, member, null, null, ofCustomer, null, //
    ]);
  });

  test('the pages of other features get the way to the files of what the person may bring', () {
    List<String?> ways(Set<WorkspacePermission> held) {
      final container = scope(_Registry(), held: held);
      return [for (final records in FromFile.values) container.read(fromFilePageProvider(records))];
    }

    const page = Routes.takeOn;
    expect(ways(WorkspacePermission.values.toSet()), [
      page, '$page?kind=customers', '$page?kind=suppliers', '$page?kind=items', //
    ]);
    expect(ways({WorkspacePermission.managePurchases}), [page, null, '$page?kind=suppliers', null]);
    expect(ways({}), [null, null, null, null]);
  });

  test('once a file has made its records, the lists that show them are read again', () {
    Set<Object> readAgain(TakeOnKind kind) => {
      for (final table in takeOnTablesOf(kind)) ...invalidationFor(table).providers,
    };
    expect(readAgain(TakeOnKind.customers), contains(billingCustomersProvider));
    expect(readAgain(TakeOnKind.suppliers), contains(suppliersProvider));
    expect(readAgain(TakeOnKind.items), containsAll([stockItemsProvider, stockRegistryWalkProvider]));
    expect(readAgain(TakeOnKind.stock), containsAll([stockOnHandWalkProvider, stockRegistryWalkProvider]));
  });
}
