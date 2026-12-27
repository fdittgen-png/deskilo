// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the rest of the app tells the feature about the records a file made or met. Customers, suppliers and stock belong
// to other features, so the app sets the providers (lib/app/take_on_wiring.dart).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/take_on_batch.dart';
import '../domain/take_on_kind.dart';
import '../domain/take_on_workbook.dart';

/// The address of one record by its id.
typedef TakeOnRecordPage = String Function(String id);

/// Where the records of a kind open, or null when the person may not open them.
final takeOnRecordPageProvider = Provider.family<TakeOnRecordPage?, TakeOnKind>((ref, kind) => null);

/// The address of the record a line resembles, or null where the person may not open it or it has no page of its own.
typedef TakeOnRemarkPage = String? Function(TakeOnRemark remark);

/// The way to somebody who is here already.
final takeOnRemarkPageProvider = Provider<TakeOnRemarkPage>((ref) => (_) => null);

/// Which records are asked for: the ones of one kind in one business. [numbered] is for a file to keep: the records have
/// their numbers too, and their true names also while the app is being filmed.
typedef TakeOnRecordsKey = ({String workspaceId, TakeOnKind kind, bool numbered});

/// What the business calls its records, by their id. It fails with a TakeOnFailure and nothing else.
final takeOnRecordsProvider = FutureProvider.autoDispose.family<Map<String, TakeOnRecord>, TakeOnRecordsKey>(
  (ref, key) => const {},
  // a line stands without the name, and whoever saves a file tries again
  retry: (_, _) => null,
  name: 'takeOnRecordsProvider',
);

/// The tables whose reads show the records of [kind], as the features that own them name them.
List<String> takeOnTablesOf(TakeOnKind? kind) => switch (kind) {
  // a customer's number is on its row among the members
  TakeOnKind.customers => const ['billing_customers', 'members'],
  TakeOnKind.suppliers => const ['suppliers'],
  // an item is a service, and its barcode stands in the list of items
  TakeOnKind.items => const ['services', 'item_codes'],
  TakeOnKind.stock => const ['stock_movements'],
  null => const [],
};
