// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether an invoice is paid is asked of one answer, in the database: invoice_standing, and invoice_paid_answer for what an invoice
// was written for. A payment is matched with the invoice that collects the money, so a function that looks for a match of one single
// invoice reads "unpaid" for good once that invoice was taken into a collective one.
//
// Every function that names invoice_matches stands here under the reason why it may; a new one fails until it asks the answer
// instead, or is put under a reason that is true for it.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The functions that may read the matches, by the reason.
const _readers = <String, List<String>>{
  'the parts of the one answer': [
    'invoice_balance', 'invoice_paid_answer', 'invoice_payments_standing', 'invoice_settled_by_payment', 'invoice_settled_cents',
  ],
  'asks the answer for an invoice in a collective one, and reads the payments of an invoice alone beside it': [
    'deposit_paid_at_another_rate', 'deposit_rate_pairs', 'invoices_collected_follow', 'quote_deposit_json', 'service_fulfilment_json',
    'session_deposits_on_capture', 'session_place_purchases_on_capture', 'standalone_invoice_deposit_lines',
  ],
  'writes, confirms or undoes a match, or keeps its history': [
    'bank_line_refund_core', 'bank_line_take_back', 'bank_line_unmatch_part', 'counter_invoice_part_confirm',
    'counter_invoice_payment_reverse_v1', 'credit_note_refund_apply', 'credit_note_refund_decided', 'credit_note_refund_pay',
    'invoice_match_history_event', 'invoice_match_history_rows', 'ledger_entries_append_only', 'match_invoice_part',
    'order_deposit_payment_back', 'release_invoice_payment', 'request_invoice_writeoff', 'respond_to_event', 'unmatch_bank_line_in_v1',
  ],
  'whether this very document may take a payment, a payout or a correction': [
    'create_invoice', 'credit_note_refund_check', 'credit_note_refund_due_cents', 'credit_note_refund_needs_approval',
    'credit_note_used_up_cents', 'invoice_match_blocker', 'move_payment_credit_v1', 'offset_member_claim_v1',
    'payment_invoice_capacity_v1', 'settle_invoices', 'void_invoice',
  ],
  'lists the payments themselves, or the debt of the invoice that collects it': [
    'accounting_source_snapshot_v1', 'bank_line_facts', 'bank_refund_facts', 'bank_refunds_unpaid', 'bank_statement_lines_v1',
    'calendar_items', 'compute_postings', 'invoice_dunning_state_core', 'invoice_matches_at', 'invoice_member_matches_at',
    'invoice_members_matches_at', 'invoice_receipt_lists', 'kpi_customer_quality', 'my_finance_overview', 'my_finance_overview_v2',
    'period_check_checks', 'period_check_exports', 'period_check_moves', 'reconcile_workspace',
    'vat_return_parts',
  ],
  // not a reason but a gap that is known: it counts an invoice as open beside the collective invoice that collects it
  'still reads an invoice in a collective one as open: to be repaired, then taken off this list': ['member_account'],
};

/// The functions of [folder] whose text names the matches, comments left out.
Set<String> _naming(Directory folder) => {
  for (final f in folder.listSync().whereType<File>())
    if (f.path.endsWith('.sql') &&
        RegExp(r'\binvoice_matches\b').hasMatch(f.readAsStringSync().replaceAll(RegExp('--.*'), '')))
      f.uri.pathSegments.last.replaceAll('.sql', ''),
};

void main() {
  test('no other function decides from a match of one single invoice whether it is paid', () {
    final listed = [for (final names in _readers.values) ...names];
    final found = _naming(Directory('supabase/schema/functions'));
    expect(listed.toSet(), hasLength(listed.length), reason: 'a function stands under one reason');
    expect(
      found.difference(listed.toSet()),
      isEmpty,
      reason: 'ask invoice_paid_answer(invoice) or invoice_standing(invoice): a payment of a collective invoice is no match of '
          'the invoices in it. Else put the function under the reason why it may read the matches',
    );
    expect(listed.toSet().difference(found), isEmpty, reason: 'these read no match any more: take them off the list');
  });

  test('what an invoice was written for asks the answer', () {
    for (final f in ['session_entitlements_follow_settlement', 'session_deposits_follow_settlement', 'session_place_purchases_follow']) {
      expect(File('supabase/schema/functions/$f.sql').readAsStringSync(), contains('public.invoice_paid_answer('), reason: f);
    }
  });
}
