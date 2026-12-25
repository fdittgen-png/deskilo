// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/receiving_seen_store.dart';
import '../domain/einvoice_receiving.dart';
import 'money_providers.dart';

/// How receiving suppliers' invoices stands for one business. A business seen receiving is remembered on this device,
/// so that turning it off later is known as a person's choice.
final eInvoiceReceivingProvider = FutureProvider.autoDispose.family<EInvoiceReceiving, String>((ref, workspaceId) async {
  final seen = ref.watch(receivingSeenStoreProvider);
  final state = await ref.watch(eInvoiceTransmissionsProvider).fetchEInvoiceReceiving(workspaceId);
  if (state.receiving) await seen.markOn(workspaceId);
  return state;
});
