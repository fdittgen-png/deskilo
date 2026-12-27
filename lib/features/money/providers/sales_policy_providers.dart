// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether partial delivery holds for the business, a customer group or a customer. It comes with the billing customers'
// repository, so the Demo and the tests answer both from one place.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../application/sales_policy_commands.dart';
import '../domain/sales_policy.dart';
import 'billing_customer_providers.dart' show billingCustomerRepositoryProvider;

/// Whose policy is read: the business and, for a group or a customer, its identity.
typedef SalesPolicyKey = ({String workspaceId, SalesPolicyScope scope, String? id});

/// What a person does to a group's or a customer's partial delivery.
final salesPolicyCommandsProvider = Provider<SalesPolicyCommands>(
  (ref) => SalesPolicyCommands(ref.watch(billingCustomerRepositoryProvider).policies),
);

/// What holds for partial delivery at one level, as the server answers it. No silent retry: the control says that it
/// does not know what it inherits.
final _partialDeliveryProvider = FutureProvider.autoDispose.family<PartialDelivery, SalesPolicyKey>(
  (ref, key) => ref.watch(billingCustomerRepositoryProvider).policies.partialDelivery(key.workspaceId, key.scope, key.id),
  retry: (_, _) => null,
  name: '_partialDeliveryProvider',
);

/// What holds for [policy] at the level [key] names.
FutureProvider<PartialDelivery> salesPolicyProvider(SalesPolicy policy, SalesPolicyKey key) => switch (policy) {
  SalesPolicy.partialDelivery => _partialDeliveryProvider(key),
  SalesPolicy.deliveryCharges => deliveryChargesPolicyProvider(key),
};

/// Reads every policy again after a customer or a group changed: who is in the group may inherit something else now.
void salesPoliciesChanged(void Function(ProviderOrFamily provider) invalidate) {
  invalidate(_partialDeliveryProvider);
  invalidate(deliveryChargesPolicyProvider);
}

/// What holds for the delivery charges at one level, read like the partial delivery.
final deliveryChargesPolicyProvider = FutureProvider.autoDispose.family<PartialDelivery, SalesPolicyKey>(
  (ref, key) => ref.watch(billingCustomerRepositoryProvider).policies.deliveryCharges(key.workspaceId, key.scope, key.id),
  retry: (_, _) => null,
  name: 'deliveryChargesPolicyProvider',
);
