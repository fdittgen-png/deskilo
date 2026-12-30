// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person may bring from a file, and what its records are called and where they open. Customers, suppliers and
// stock belong to other features, so the feature take_on asks providers that are set here, where all of them are.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/navigation/from_file_page.dart';
import '../core/navigation/routes.dart';
import '../core/people/same_person.dart';
import '../core/trace/trace_logger.dart';
import '../features/money/providers/billing_customer_providers.dart';
import '../features/money/providers/supplier_providers.dart';
import '../features/stock/domain/stock_page.dart';
import '../features/stock/providers/stock_providers.dart';
import '../features/take_on/data/take_on_refusals.dart';
import '../features/take_on/domain/take_on_kind.dart';
import '../features/take_on/domain/take_on_workbook.dart';
import '../features/take_on/providers/take_on_providers.dart';
import '../features/take_on/providers/take_on_record_providers.dart';
import '../features/workspace/domain/member.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';
import 'record_rights.dart';
import 'route_access.dart';

/// The kinds whoever holds [held] may bring from a file in a business with [features], in the order they are brought:
/// those of which the person may make one record by hand. None while the function is off.
List<TakeOnKind> takeOnKindsFor(Set<WorkspaceFeature> features, Set<WorkspacePermission> held) => [
  if (features.contains(WorkspaceFeature.dataTakeOn))
    for (final kind in TakeOnKind.values)
      if (switch (kind) {
        TakeOnKind.customers => mayAddCustomer(features, held),
        TakeOnKind.suppliers => mayAddSupplier(features, held),
        TakeOnKind.items => mayAddItem(features, held),
        TakeOnKind.stock => mayEnterOpeningStock(features, held),
      })
        kind,
];

/// Puts what the feature take_on asks the rest of the app in a scope's overrides (main.dart, the demo container, the test
/// helpers): what the person may bring from a file, and what its records are called and where they open. The pages of the
/// other features get the way to its page here too.
final List<Override> takeOnFromApp = [
  takeOnKindsProvider.overrideWith(
    (ref) => takeOnKindsFor(ref.watch(enabledFeaturesSyncProvider), ref.watch(myPermissionsProvider)),
  ),
  takeOnRecordPageProvider.overrideWith(
    (ref, kind) => ref.watch(takeOnKindsProvider).contains(kind) ? (id) => _pageOf(kind, id) : null,
  ),
  takeOnRemarkPageProvider.overrideWith((ref) {
    final features = ref.watch(enabledFeaturesSyncProvider);
    final held = ref.watch(myPermissionsProvider);
    return (hit) => _personPageOf(hit, features, held);
  }),
  takeOnRecordsProvider.overrideWith(_recordsOf),
  fromFilePageProvider.overrideWith((ref, records) => _fromFilePage(ref.watch(takeOnKindsProvider), records)),
];

/// The page that brings [records] for whoever may bring [kinds], with their card in sight; null without the right.
String? _fromFilePage(List<TakeOnKind> kinds, FromFile records) {
  final kind = switch (records) {
    FromFile.anything => null,
    FromFile.customers => TakeOnKind.customers,
    FromFile.suppliers => TakeOnKind.suppliers,
    FromFile.items => TakeOnKind.items,
  };
  if (kind == null) return kinds.isEmpty ? null : Routes.takeOn;
  return kinds.contains(kind) ? Routes.takeOnOf(kind.wire) : null;
}

/// The most rows the registry of items answers at once.
const _registryPart = 200;

/// The page of the record [id] of [kind].
String _pageOf(TakeOnKind kind, String id) => switch (kind) {
  TakeOnKind.customers => Routes.moneyCustomer(id),
  TakeOnKind.suppliers => '${Routes.moneySuppliers}/${Uri.encodeComponent(id)}',
  TakeOnKind.items => '${Routes.stockItems}/${Uri.encodeComponent(id)}',
  TakeOnKind.stock => Routes.stockMovement(id),
};

/// The page of [hit] for whoever holds [held] in a business with [features]; for a contact the one of the customer or supplier
/// they belong to. A teacher has no page of their own.
String? _personPageOf(PersonHit hit, Set<WorkspaceFeature> features, Set<WorkspacePermission> held) {
  String? open(TakeOnKind kind, String? id) {
    final opens = switch (kind) {
      TakeOnKind.customers =>
        features.contains(WorkspaceFeature.billingCustomers) && mayOpen(Routes.moneyCustomers, held),
      _ => suppliersOpenWith(features) && mayOpen(Routes.moneySuppliers, held),
    };
    return opens && id != null ? _pageOf(kind, id) : null;
  }

  return switch (hit.kind) {
    PersonHitKind.customer => open(TakeOnKind.customers, hit.id),
    PersonHitKind.customerContact => open(TakeOnKind.customers, hit.ofId),
    PersonHitKind.supplier => open(TakeOnKind.suppliers, hit.id),
    PersonHitKind.supplierContact => open(TakeOnKind.suppliers, hit.ofId),
    PersonHitKind.member || PersonHitKind.client || PersonHitKind.formerMember => Routes.member(hit.id),
    PersonHitKind.teacher => null,
  };
}

/// What the business calls the records [key] asks for, read from the lists of the features that own them. A list that
/// cannot be read fails as every read of take_on does.
Future<Map<String, TakeOnRecord>> _recordsOf(Ref ref, TakeOnRecordsKey key) async {
  try {
    return await switch (key.kind) {
      TakeOnKind.customers => _customers(ref, key),
      TakeOnKind.suppliers => _suppliers(ref, key),
      TakeOnKind.items => _items(ref, key),
      // a movement has neither a number nor a name
      TakeOnKind.stock => Future.value(const {}),
    };
  } on Object catch (error, stack) {
    TraceLogger.instance.warn('take_on', 'the records were not read', error: error, stackTrace: stack);
    Error.throwWithStackTrace(takeOnFailureFrom(error), stack);
  }
}

/// The customers; the number of each is on its row among the members.
Future<Map<String, TakeOnRecord>> _customers(Ref ref, TakeOnRecordsKey key) async {
  final customers = key.numbered
      ? billingCustomersAsSentProvider((workspaceId: key.workspaceId, oneTime: false))
      : billingCustomersProvider(key.workspaceId);
  final read = ref.watch(customers.future);
  // the customers may fail first: then nobody waits for the members any more
  final members = key.numbered ? (ref.watch(workspaceMembersProvider.future)..ignore()) : null;
  final parties = await read;
  final numbers = {for (final member in (await members ?? const <Member>[]).withCustomers) member.id: member.memberNumber};
  return {
    for (final party in parties) party.subjectId: (number: numbers[party.subjectId] ?? '', name: party.displayName),
  };
}

/// The suppliers with the numbers they were given.
Future<Map<String, TakeOnRecord>> _suppliers(Ref ref, TakeOnRecordsKey key) async {
  final suppliers = key.numbered ? suppliersAsSentProvider(key.workspaceId) : suppliersProvider(key.workspaceId);
  return {
    for (final supplier in await ref.watch(suppliers.future))
      supplier.id: (number: supplier.number, name: supplier.name),
  };
}

/// The items; the barcode of each is in the registry, which is read part by part.
Future<Map<String, TakeOnRecord>> _items(Ref ref, TakeOnRecordsKey key) async {
  final registry = ref.watch(stockRegistryProvider);
  final items = await ref.watch(stockItemsProvider(key.workspaceId).future);
  final barcodes = <String, String>{};
  StockCursor? after;
  if (key.numbered) {
    do {
      final part = await registry.page(key.workspaceId, limit: _registryPart, after: after);
      for (final row in part.rows) {
        // the row without a variant is the item itself, which a file brings
        if (row.barcode case final code? when row.variantId == null) barcodes[row.itemId] = code;
      }
      after = part.complete ? null : part.next;
    } while (after != null);
  }
  return {for (final item in items) item.id: (number: barcodes[item.id] ?? '', name: item.name)};
}
