// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where it is read which rentals are on an invoice and which still wait for one.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_rental_charge_repository.dart';
import '../domain/rental_charges.dart';
import 'credit_providers.dart';
import 'money_workspace_seam.dart';

/// Where the rentals' charges are read.
final rentalChargeRepositoryProvider = Provider<RentalChargeRepository>(
  (ref) => SupabaseRentalChargeRepository(ref.watch(moneyClientProvider)),
);

/// The rentals of a business that no invoice has taken yet, the earliest first, those still to come among them. Read again
/// after an invoice is issued or voided and after a rental is made or cancelled: whoever does that invalidates it.
final rentalsToInvoiceProvider = FutureProvider.autoDispose.family<List<RentalToInvoice>, String>(
  (ref, workspaceId) => ref.watch(rentalChargeRepositoryProvider).toInvoice(workspaceId),
  retry: (_, _) => null,
  name: 'rentalsToInvoiceProvider',
);

/// Whether the person may open the invoice of a customer here: the business invoices, and they issue invoices or read the
/// finances. Whoever reads only their own money may open their own invoices, not a customer's.
final mayOpenCustomerInvoiceProvider = Provider<bool>((ref) {
  final held = ref.watch(myPermissionsProvider);
  return ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.invoicing) &&
      (held.contains(WorkspacePermission.issueInvoices) || held.contains(WorkspacePermission.viewFinances));
});

/// Whether the person may issue credit notes here: the business uses them, and the person issues invoices. The server asks
/// the same of every credit note.
final mayIssueCreditNotesProvider = Provider<bool>(
  (ref) =>
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.invoiceCreditNotes) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices),
);
