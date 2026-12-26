// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customers' codes as the pages read them. Every use asks [customerItemCodesOnProvider], the one place that knows the
// function needs the stock beside the customers.
import 'package:flutter/foundation.dart' show ValueChanged;
import 'package:flutter/widgets.dart' show Widget;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_providers.dart';
import '../data/supabase_customer_item_codes.dart';
import '../domain/customer_item_code.dart';
import 'billing_customer_names.dart' show billingCustomersReadableProvider;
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

/// Whether the person sees the customers' codes: the business uses them and the person may read the customers.
final customerCodesReadableProvider = Provider<bool>(
  (ref) => ref.watch(customerItemCodesOnProvider) && ref.watch(billingCustomersReadableProvider),
);

/// Whether the person makes and changes them: that takes the stock too. While the app is filmed they are only read, as
/// everything kept under a customer is.
final customerCodesEditableProvider = Provider<bool>(
  (ref) =>
      ref.watch(customerCodesReadableProvider) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageStock) &&
      !ref.watch(recordingPrivacyProvider),
);

/// Draws the camera and the tag reader for the codes of a document and hands on each code as read; the composition root
/// wires the stock's own behind it. Null where the business does not scan.
typedef DocumentCodeScanner = Widget Function(ValueChanged<String> onCode);
final documentCodeScannerProvider = Provider<DocumentCodeScanner?>((ref) => null);

/// Whose codes are read: those of one customer or of one item.
typedef CustomerCodesKey = ({String workspaceId, String? customerId, String? itemId});

/// The codes of a customer or of an item, those no longer used too. No silent retry: the card offers its own.
final customerItemCodesProvider = FutureProvider.autoDispose.family<List<CustomerItemCode>, CustomerCodesKey>(
  (ref, key) => ref.watch(customerItemCodesPortProvider).codes(key.workspaceId, customerId: key.customerId, itemId: key.itemId),
  retry: (_, _) => null,
  name: 'customerItemCodesProvider',
);
