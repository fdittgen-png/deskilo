// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which customers have rentals to invoice now, for whoever may invoice them.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/read_to_end.dart';
import '../../../core/time/clock.dart';
import '../application/customer_rentals.dart';
import '../domain/rental_charges.dart';
import 'money_workspace_seam.dart';
import 'rental_charge_providers.dart';

/// Whether the person may invoice a customer's rentals here: the business rents places to customers and makes single
/// invoices, and the person manages billing (what the server asks for the read) and issues invoices.
final mayInvoiceRentalsProvider = Provider<bool>(
  (ref) =>
      ref.watch(enabledFeaturesSyncProvider).containsAll(const [
        WorkspaceFeature.spaceRental,
        WorkspaceFeature.standaloneInvoicing,
      ]) &&
      ref.watch(myPermissionsProvider).containsAll(const [
        WorkspacePermission.manageBilling,
        WorkspacePermission.issueInvoices,
      ]),
);

/// The customers with rentals up to the business's today that no invoice has taken. Nothing is read, and nobody is listed,
/// for a person who may not invoice them. The rentals are those of the open business, so it is held until that is known.
final customersWithRentalsDueProvider = FutureProvider.autoDispose<List<CustomerRentals>>((ref) => readToEnd(ref, () async {
  if (!ref.watch(mayInvoiceRentalsProvider)) return const [];
  final dayOf = ref.watch(businessDateOfProvider);
  final today = dayOf(ref.watch(clockProvider).now());
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  final open = await ref.watch(rentalsToInvoiceProvider(workspaceId).future);
  return rentalsByCustomer(rentalsDue(open, today: today, dayOf: dayOf));
}), retry: (_, _) => null, name: 'customersWithRentalsDueProvider');
