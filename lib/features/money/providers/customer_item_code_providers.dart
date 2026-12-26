// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customers' codes as the pages read them. Every use asks [customerItemCodesOnProvider], the one place that knows the
// function needs the stock beside the customers.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../data/supabase_customer_item_codes.dart';
import '../domain/customer_item_code.dart';
import 'billing_customer_names.dart' show billingCustomersReadableProvider;
import 'credit_providers.dart' show moneyClientProvider;

/// Whether the business uses its customers' codes: the function is on, and so is the stock, which the server asks for too.
final customerItemCodesOnProvider = Provider<bool>(
  (ref) => ref
      .watch(enabledFeaturesSyncProvider)
      .containsAll(const {WorkspaceFeature.customerItemCodes, WorkspaceFeature.stockManagement}),
);

/// Whether the person sees the cards: the codes are on and the person may read the customers.
final customerItemCodesShownProvider = Provider<bool>(
  (ref) => ref.watch(customerItemCodesOnProvider) && ref.watch(billingCustomersReadableProvider),
);

/// Whether the person adds and changes codes: who sees them and also configures the stock.
final customerItemCodesEditableProvider = Provider<bool>(
  (ref) =>
      ref.watch(customerItemCodesShownProvider) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageStock),
);

/// The customers' codes: the server's, or the Demo's in its place.
final customerItemCodesPortProvider = Provider<CustomerItemCodesPort>(
  (ref) => SupabaseCustomerItemCodes(ref.watch(moneyClientProvider)),
);

/// Whose codes are read: those of one customer or of one item.
typedef CustomerCodesKey = ({String workspaceId, String? customerId, String? itemId});

/// The codes of a customer or of an item, those no longer used too. No silent retry: the card offers its own.
final customerItemCodesProvider = FutureProvider.autoDispose.family<List<CustomerItemCode>, CustomerCodesKey>(
  (ref, key) => ref.watch(customerItemCodesPortProvider).codes(key.workspaceId, customerId: key.customerId, itemId: key.itemId),
  retry: (_, _) => null,
  name: 'customerItemCodesProvider',
);
