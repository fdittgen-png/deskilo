// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/einvoice_receiving.dart';
import 'money_providers.dart';

/// How receiving suppliers' invoices stands for one business.
final eInvoiceReceivingProvider = FutureProvider.autoDispose.family<EInvoiceReceiving, String>(
  (ref, workspaceId) => ref.watch(eInvoiceTransmissionsProvider).fetchEInvoiceReceiving(workspaceId),
  name: 'eInvoiceReceivingProvider',
);
