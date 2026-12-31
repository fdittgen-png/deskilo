// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A figure of What needs you is read again after a write of this app that touches it. Which functions do is read here from the
// server's own text (supabase/schema/functions): one that writes the records a source counts, or calls one that does, and that
// the app names, has to stand in attentionWrites.
import 'dart:io';

import 'package:deskilo/app/attention_writes.dart';
import 'package:flutter_test/flutter_test.dart';

/// The records each source counts.
const _records = {
  'members': ['members'],
  'reversals': ['payment_intents'],
  'purchaseApprovals': ['purchase_documents'],
  'settlementReviews': ['provider_settlement_reviews'],
  'linkedInvoices': ['einvoice_inbox', 'purchase_sources', 'purchase_documents'],
  'eInvoiceInbox': ['einvoice_inbox', 'einvoice_deliveries', 'purchase_sources', 'purchase_documents'],
  'bankLines': ['bank_statement_lines', 'bank_statements'],
  'vatReturns': ['vat_declarations'],
  'accountingConnections': ['accounting_connections'],
  'goodsProofs': ['goods_proof_records', 'invoices'],
  'rightsRequests': ['rights_requests'],
  'linkRequests': ['billing_party_links', 'party_links'],
  'supplierLinkLimits': ['party_links'],
  'customerLinkLimits': ['billing_party_links'],
  // what is on order keeps goods from being low
  'stockLow': ['stock_movements', 'stock_reorder_points', 'purchase_orders'],
  'stockCounts': ['stock_counts'],
  'stockCountTasks': ['stock_count_tasks'],
  'stockTransfers': ['stock_transfers'],
  'placeOffers': ['session_bookings'],
  'cardPayments': ['counter_tenders'],
  'tillSignatures': ['counter_tse_transactions'],
  'invoiceMails': ['invoice_email_sends', 'reminder_email_sends'],
  'orderMails': ['purchase_order_sends'],
  'classNotices': ['session_notice_deliveries'],
  'accountingTransfers': ['accounting_deliveries'],
  'accountingUnclear': ['accounting_deliveries'],
  'passNotices': ['session_notice_deliveries', 'session_entitlements'],
  'roomNotices': ['session_notice_deliveries', 'session_room_reservations'],
  'refusedStatuses': ['identity_status_outbox', 'membership_fact_state'],
};

/// Sent by a read each time it opens, not by a person's act: what they change comes with the change feed.
const _sweeps = {'sweep_pending_events', 'sweep_billing_invoices'};

/// The text of every function of the server, by its name, without its comments and without the commands it only lists for the
/// scheduler (between $job$ marks): those are text there, and nothing in the function runs them.
Map<String, String> _functions() => {
  for (final f in Directory('supabase/schema/functions').listSync().whereType<File>())
    if (f.path.endsWith('.sql'))
      f.uri.pathSegments.last.replaceAll('.sql', ''): f
          .readAsStringSync()
          .replaceAll(RegExp('--[^\n]*'), '')
          .replaceAll(RegExp(r'\$job\$.*?\$job\$', dotAll: true), '')
          .toLowerCase(),
};

/// Every name in quotes in the app's own code: a function it calls is among them.
Set<String> _namedByTheApp() {
  final quoted = RegExp("'([a-z][a-z0-9_]+)'");
  return {
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
      if (f.path.endsWith('.dart') && !f.path.contains('/l10n/') && !f.path.endsWith('attention_writes.dart'))
        for (final m in quoted.allMatches(f.readAsStringSync())) m.group(1)!,
  };
}

void main() {
  test('every function the app calls that writes what a source counts is named for that source', () {
    final functions = _functions();
    final word = RegExp(r'\b([a-z_][a-z0-9_]*)\s*\(');
    final calls = {
      for (final MapEntry(:key, :value) in functions.entries)
        key: {
          for (final m in word.allMatches(value))
            if (m.group(1) != key && functions.containsKey(m.group(1))) m.group(1)!,
        },
    };
    final app = _namedByTheApp();
    final missing = <String, List<String>>{};
    for (final MapEntry(key: source, value: tables) in _records.entries) {
      final written = RegExp('(insert\\s+into|update|delete\\s+from)\\s+(only\\s+)?(public\\.)?(${tables.join('|')})\\b');
      final writers = {
        for (final MapEntry(:key, :value) in functions.entries)
          if (written.hasMatch(value)) key,
      };
      expect(writers, isNotEmpty, reason: '$source: no function writes $tables, so this test looks at nothing');
      for (var before = 0; before != writers.length;) {
        before = writers.length;
        writers.addAll([
          for (final MapEntry(:key, :value) in calls.entries)
            if (value.any(writers.contains)) key,
        ]);
      }
      final forgotten = writers.intersection(app).difference(attentionWrites[source] ?? const {}).difference(_sweeps);
      if (forgotten.isNotEmpty) missing[source] = [...forgotten]..sort();
      expect(attentionWrites[source], containsAll(tables), reason: '$source: a table written directly');
    }
    expect(missing, isEmpty, reason: 'name these in lib/app/attention_writes.dart');
    expect(attentionWrites.keys.toSet(), _records.keys.toSet());
  });
}
