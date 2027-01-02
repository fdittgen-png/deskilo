// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payments and the reminders of one customer's invoices, read from the tables that keep them, one row each.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../domain/invoice_match_row.dart';
import '../domain/invoice_steps.dart';
import 'workspace_timezone_read.dart';

/// The invoice of a row of [table], read beside it to keep only the rows of one customer.
String _ofCustomer(String table) => 'invoice:invoices!${table}_invoice_id_fkey!inner(member_id)';

/// What happened to the invoices of [customerId] in [workspaceId]. Both lists are paged to their end: one cut at the
/// server's limit would leave out a payment without a word. A payment whose request waits is left out; a request the
/// reader may not see does not hide its payment.
Future<InvoiceSteps> readInvoiceSteps(SupabaseClient client, String workspaceId, String customerId) async {
  const parts = 'invoice_match_payments', sent = 'invoice_reminders';
  final (paid, reminded, timezone) = await (
    fetchAllPages(
      table: parts,
      build: () => client
          .from(parts)
          .select(
            'id, invoice_id, amount_cents, matched_at, ${_ofCustomer(parts)}, '
            'request:events!invoice_match_payments_event_id_fkey(status)',
          )
          .eq('workspace_id', workspaceId)
          .eq('invoice.member_id', customerId)
          .order('id', ascending: true),
    ),
    fetchAllPages(
      table: sent,
      build: () => client
          .from(sent)
          .select('id, invoice_id, sent_at, ${_ofCustomer(sent)}')
          .eq('workspace_id', workspaceId)
          .eq('invoice.member_id', customerId)
          .order('id', ascending: true),
    ),
    workspaceTimezone(client, workspaceId),
  ).wait;
  bool waits(Map<String, dynamic> row) =>
      MatchStatus.fromWire((row['request'] as Map?)?['status'] as String? ?? '') == MatchStatus.pending;
  final reminders = <String, List<DateTime>>{};
  for (final row in reminded) {
    (reminders[row['invoice_id'] as String] ??= []).add(DateTime.parse(row['sent_at'] as String));
  }
  for (final days in reminders.values) {
    days.sort();
  }
  return InvoiceSteps(
    payments: instalmentsByInvoice([
      for (final row in paid)
        if (!waits(row)) invoiceInstalmentOf(JsonReader(row, context: parts), timezone: timezone),
    ]),
    reminders: reminders,
  );
}
