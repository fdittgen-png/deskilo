// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The addresses of the current business's billing customers. They come with the
// billing customers' repository, so the Demo and the tests answer both from one
// place.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/customer_address_commands.dart';
import '../domain/customer_address.dart';
import 'billing_customer_providers.dart' show billingCustomerRepositoryProvider;
import 'customer_contact_providers.dart' show CustomerKey;

/// What a person does to a customer's addresses.
final customerAddressCommandsProvider = Provider<CustomerAddressCommands>(
  (ref) => CustomerAddressCommands(ref.watch(billingCustomerRepositoryProvider).addresses),
);

/// Every address of one customer, archived ones included. No silent retry: the record offers its own.
final customerAddressesProvider = FutureProvider.autoDispose.family<List<CustomerAddress>, CustomerKey>(
  (ref, key) => ref.watch(billingCustomerRepositoryProvider).addresses.addresses(key.workspaceId, key.subjectId),
  retry: (_, _) => null,
  name: 'customerAddressesProvider',
);
