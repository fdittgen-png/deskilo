// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Giving up the rest of an invoice in the Demo, by the server's rules (invoice_match_writeoff_amount and the decision of
// an invoice_writeoff request): only a part-paid invoice, once, and never while a payment of it waits.
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import '../demo_money.dart';
import 'demo_payment_apply.dart' show demoInvoiceBalance;

/// The invoice whose rest [request] asks to give up; null for a request of another kind.
Invoice? _writtenOff(DemoMoney m, WorkspaceEvent request) => request.type != EventType.invoiceWriteoff
    ? null
    : m.invoices.where((i) => i.id == request.payload['invoice_id']).firstOrNull;

/// Refuses (DKI17) to approve the write-off [request] while a payment of its invoice waits, which may have come after the
/// request: it goes on waiting until that payment is decided.
void demoRefuseWaitingWriteOff(DemoMoney m, WorkspaceEvent request) {
  final invoice = _writtenOff(m, request);
  if (invoice == null) return;
  final waiting = demoInvoiceBalance(m, invoice).waiting;
  if (waiting <= 0) return;
  throw PostgrestException(
    message: 'a payment of this invoice waits for its approval',
    code: DkCode.dki17,
    details: '{"waiting_cents": $waiting}',
  );
}

/// Gives up the rest of the invoice of [request], which was approved: its match says since when. A match that was paid
/// whole meanwhile, or whose rest was given up already, stays as it is.
void demoWriteOffApproved(DemoMoney m, WorkspaceEvent request) {
  final invoice = _writtenOff(m, request);
  final match = invoice == null ? null : m.invoiceMatchesStore[invoice.id];
  if (match == null || match.settles != MatchResolution.underAccepted || match.writeoffAt != null) return;
  m.invoiceMatchesStore[match.invoiceId] = match.copyWith(writeoffAt: m.clock());
}
