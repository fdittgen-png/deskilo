// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the form that records a payment on an invoice starts from: a payment whose answer got lost, and the ways the
// business's payments were made.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../events/domain/workspace_event.dart';
import '../../events/providers/event_providers.dart';
import '../domain/invoice_payment.dart';
import 'outstanding_attempts.dart';

/// The payments that were sent and whose answer is not known, by invoice: a form opened again by the account that sent
/// one goes on with its request.
final outstandingInvoicePaymentsProvider = outstandingAttemptsProvider<InvoicePaymentRequest>();

/// The ways of the recorded payments this person can read, the newest first; none while they are not read, which only
/// changes what the form proposes.
final usedPaymentWaysProvider = Provider.autoDispose<List<Object?>>(
  (ref) => [
    // empty-ok: a proposal; without it the form opens on the first way the app offers
    for (final event in ref.watch(eventsProvider).value ?? const <WorkspaceEvent>[])
      if (event.type == EventType.payment) event.payload['method'],
  ],
);
