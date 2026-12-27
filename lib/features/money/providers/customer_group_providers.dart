// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customer groups of the current business. They come with the billing
// customers' repository, so the Demo and the tests answer both from one place.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/customer_group_commands.dart';
import '../domain/customer_group.dart';
import 'billing_customer_providers.dart' show billingCustomerRepositoryProvider;

/// What a person does to the customer groups.
final customerGroupCommandsProvider = Provider<CustomerGroupCommands>(
  (ref) => CustomerGroupCommands(ref.watch(billingCustomerRepositoryProvider).groups),
);

/// Every customer group of one business, archived ones included. No silent retry: the page offers its own.
final customerGroupsProvider = FutureProvider.autoDispose.family<List<CustomerGroup>, String>(
  (ref, workspaceId) => ref.watch(billingCustomerRepositoryProvider).groups.groups(workspaceId),
  retry: (_, _) => null,
  name: 'customerGroupsProvider',
);
