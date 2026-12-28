// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT numbers customers have in other countries. They come with the billing customers' repository, so the Demo and the tests
// answer both from one place.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/customer_vat_number_commands.dart';
import '../domain/customer_vat_number.dart';
import 'billing_customer_providers.dart' show billingCustomerRepositoryProvider;
import 'customer_contact_providers.dart' show CustomerKey;
import 'vies_providers.dart' show checkViesProvider;

/// What a person does to a customer's further VAT numbers.
final customerVatNumberCommandsProvider = Provider<CustomerVatNumberCommands>(
  (ref) => CustomerVatNumberCommands(ref.watch(billingCustomerRepositoryProvider).vatNumbers, ref.watch(checkViesProvider)),
);

/// The further VAT numbers of one customer with their checks. No silent retry: the record offers its own.
final customerVatNumbersProvider = FutureProvider.autoDispose.family<CustomerVatNumbers, CustomerKey>(
  (ref, key) => ref.watch(billingCustomerRepositoryProvider).vatNumbers.numbers(key.workspaceId, key.subjectId),
  retry: (_, _) => null,
  name: 'customerVatNumbersProvider',
);
