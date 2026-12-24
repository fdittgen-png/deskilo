// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One invoice, for a page whose invoice is not in the list this app has read: issued on another device a moment ago, or
// opened while the list could not be read.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'money_queries_providers.dart';
import 'money_workspace_seam.dart';

/// The invoice with this id as the server sends it; null when it says that there is none this person may read.
final invoiceByIdProvider = FutureProvider.autoDispose.family<Invoice?, String>((ref, invoiceId) async {
  final queries = ref.watch(invoiceQueriesProvider);
  final workspaceId = await currentWorkspaceId(ref);
  return workspaceId == null ? null : queries.fetchInvoice(workspaceId, invoiceId);
}, name: 'invoiceByIdProvider', retry: (_, _) => null);
