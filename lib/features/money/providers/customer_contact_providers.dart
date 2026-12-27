// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The contacts of the current business's customers and the persons an order of
// a customer may name. The Demo overrides the repository.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/customer_contact_commands.dart';
import '../data/supabase_customer_contact_repository.dart';
import '../domain/customer_contact.dart';
import 'credit_providers.dart' show moneyClientProvider;

export '../data/in_memory_customer_contact_repository.dart' show InMemoryCustomerContacts;

/// The repository of the customers' contacts. The Demo overrides it.
final customerContactRepositoryProvider = Provider<CustomerContactRepository>(
  (ref) => SupabaseCustomerContactRepository(ref.watch(moneyClientProvider)),
);

/// What a person does to the contacts of a customer.
final customerContactCommandsProvider = Provider<CustomerContactCommands>(
  (ref) => CustomerContactCommands(ref.watch(customerContactRepositoryProvider)),
);

/// One customer of one business.
typedef CustomerKey = ({String workspaceId, String subjectId});

/// Every contact of one customer, retired ones included.
final customerContactsProvider = FutureProvider.autoDispose.family<List<CustomerContact>, CustomerKey>(
  (ref, key) => ref.watch(customerContactCommandsProvider).contacts(key.workspaceId, key.subjectId),
  retry: (_, _) => null,
  name: 'customerContactsProvider',
);

/// The persons an order of one customer may name, in the order the server offers them.
final orderContactSuggestionsProvider = FutureProvider.autoDispose.family<List<OrderContactSuggestion>, CustomerKey>(
  (ref, key) => ref.watch(customerContactCommandsProvider).suggestions(key.workspaceId, key.subjectId),
  retry: (_, _) => null,
  name: 'orderContactSuggestionsProvider',
);
