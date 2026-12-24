// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A draft of a supplier's bill as it is opened to be changed, and the refusal that asks for its date.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/app_failure_from.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/features/enabled_feature_keys.dart';
import '../domain/purchase.dart';
import '../providers/credit_providers.dart';
import '../providers/purchase_order_providers.dart';
import '../providers/purchase_providers.dart';

/// A draft bill as it is opened to be changed: what it says, and the order it charges.
typedef SavedBill = ({PurchaseBillDraft draft, String? orderId});

/// Reads what the page of the draft [bill] does not hold: its order and its exchange rate. A failed read is thrown: a form
/// without them would save the bill without them.
Future<SavedBill> readSavedBill(WidgetRef ref, String workspaceId, PurchaseDetail bill) async {
  final id = bill.summary.id;
  final space = ref.read(spaceCurrencyProvider) ?? '';
  final ordersOn = featureOn(ref.read(enabledFeatureKeysProvider), purchaseOrdersKey, byDefault: false);
  final orderId = ordersOn ? await ref.read(purchaseOrderRepositoryProvider).billOrderId(workspaceId, id) : null;
  final currency = bill.summary.currency;
  final rate = currency.isEmpty || currency == space ? null : await ref.read(purchaseRepositoryProvider).fetchExchangeRate(workspaceId, id);
  return (draft: PurchaseBillDraft.ofDetail(bill, businessCurrency: space, exchangeRate: rate?.entry), orderId: orderId);
}

/// Whether [error] refuses to send a bill because its date is missing.
bool refusesUndatedBill(Object error) => switch (appFailureFrom(error)) {
  Refusal(code: DkCode.dkg11, :final details?) => details.contains('original_date'),
  _ => false,
};
