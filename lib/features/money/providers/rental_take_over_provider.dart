// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the person may put the open rentals of a customer on a new invoice.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'money_workspace_seam.dart';

/// Whether a new invoice offers its customer's open rentals: the business rents out places and writes such invoices, and
/// the person manages billing, which the server asks of whoever reads the open rentals.
final mayTakeRentalsOverProvider = Provider<bool>((ref) {
  final on = ref.watch(enabledFeaturesSyncProvider);
  return on.contains(WorkspaceFeature.spaceRental) &&
      on.contains(WorkspaceFeature.standaloneInvoicing) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageBilling);
});
