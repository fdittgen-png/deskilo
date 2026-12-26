// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customers' codes as the pages read them. Every use asks [customerItemCodesOnProvider], the one place that knows the
// function needs the stock beside the customers.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_customer_item_codes.dart';
import '../domain/customer_item_code.dart';
import 'credit_providers.dart' show moneyClientProvider;
import 'money_workspace_seam.dart';

/// Whether the business uses its customers' codes: the function is on, and so is the stock, which the server asks for too.
final customerItemCodesOnProvider = Provider<bool>(
  (ref) => ref
      .watch(enabledFeaturesSyncProvider)
      .containsAll(const {WorkspaceFeature.customerItemCodes, WorkspaceFeature.stockManagement}),
);

/// The customers' codes: the server's, or the Demo's in its place.
final customerItemCodesPortProvider = Provider<CustomerItemCodesPort>(
  (ref) => SupabaseCustomerItemCodes(ref.watch(moneyClientProvider)),
);

/// Whose codes are read: those of one customer or of one item.
typedef _CodesKey = ({String workspaceId, String? customerId, String? itemId});

/// The codes of a customer or of an item, those no longer used too. No silent retry: the card offers its own.
final customerItemCodesProvider = FutureProvider.autoDispose.family<List<CustomerItemCode>, _CodesKey>(
  (ref, key) => ref.watch(customerItemCodesPortProvider).codes(key.workspaceId, customerId: key.customerId, itemId: key.itemId),
  retry: (_, _) => null,
  name: 'customerItemCodesProvider',
);
