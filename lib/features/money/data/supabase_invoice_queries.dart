// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/pg_code.dart';
import '../../../core/data/paged_fetch.dart';
import '../../../core/data/server_error.dart';
import '../../../core/time/business_day.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/billing_rules.dart';
import '../domain/command_receipt.dart';
import '../domain/invoice_match_row.dart';
import '../domain/invoice_queries.dart';
import '../domain/invoice_steps.dart';
import '../domain/reminder_evidence.dart';
import 'command_receipt_decoder.dart';
import 'invoice_preview_decoder.dart';
import 'invoice_reminder_fold.dart';
import 'supabase_invoice_steps.dart';
import 'workspace_timezone_read.dart';

/// What is read of an invoice: the due date and the track ids of its goods lines were frozen with it and travel with it.
const _invoiceColumns = '*, invoice_maturities(due_on, basis), invoice_line_tracks(line_id, tracks)';

/// The payment of a match row, read beside it: the row points at the ledger twice, so the key names which entry.
const _partPayment = 'ledger_entries!invoice_match_payments_payment_ledger_id_fkey';

/// The request a match row was made with, read beside it: a row without one, or whose request the reader may not see, is
/// left out.
const _partRequest = 'events!invoice_match_payments_event_id_fkey!inner';

/// #2591 C1 — the invoice reads, with their own client. The bodies are the
/// ones that lived in the money repository's part files.
class SupabaseInvoiceQueries implements InvoiceQueries {
  SupabaseInvoiceQueries(this._client);

  final SupabaseClient _client;

  @override
  Future<List<Invoice>> fetchInvoices(String workspaceId) async {
    // #1310 S2 — paged: the register and the export both read all of
    // them, and a workspace outlives 1000 invoices.
    final rows = await fetchAllPages(
      table: 'invoices',
      build: () => _client
          .from('invoices')
          .select(_invoiceColumns)
          .eq('workspace_id', workspaceId)
          .order('issued_at', ascending: false)
          .order('id', ascending: true),
    );
    if (rows.isEmpty) return const [];
    final clock = await _clockOf(workspaceId);
    return [for (final row in rows) Invoice.fromRow(row, clock: clock)];
  }

  /// The clock the invoices of this business are read on. Read with the invoices and never kept: the day of an invoice
  /// is that of the business it is read for, whichever business was open before. A failed read fails the invoices.
  Future<DateTime Function(DateTime)> _clockOf(String workspaceId) async {
    final timezone = await workspaceTimezone(_client, workspaceId);
    return (DateTime moment) => onBusinessClock(moment, timezone);
  }

  @override
  Future<Invoice?> fetchInvoice(String workspaceId, String invoiceId) async {
    try {
      final row = await _client
          .from('invoices')
          .select(_invoiceColumns)
          .eq('workspace_id', workspaceId)
          .eq('id', invoiceId)
          .maybeSingle();
      return row == null ? null : Invoice.fromRow(row, clock: await _clockOf(workspaceId));
    } on Object catch (e, st) {
      // an address whose last part is no id at all names no invoice
      if (serverErrorCode(e) == PgCode.invalidTextRepresentation) return null;
      Error.throwWithStackTrace(e, st);
    }
  }

  @override
  Future<CommandReceipt> invoiceCommandOutcome({
    required String workspaceId,
    required String requestId,
  }) async {
    final answer = await _client.rpc<Object?>(
      'financial_command_outcome_v1',
      params: {'p_workspace_id': workspaceId, 'p_request_id': requestId},
    );
    return decodeCommandReceipt(answer);
  }

  @override
  Future<List<(String, int)>> fetchConsumedPaymentIds(
    String workspaceId,
  ) async {
    // #2587 — paged to the end: a list cut at the server's cap would offer
    // an already-used payment again. The match command still rechecks
    // (and the parts' sum guard refuses) the stale candidate.
    final rows = await fetchAllPages(
      table: 'invoice_match_payments',
      build: () => _client
          .from('invoice_match_payments')
          .select('id, payment_ledger_id, amount_cents')
          .eq('workspace_id', workspaceId)
          .order('id', ascending: true),
    );
    return [
      for (final row in rows)
        (row['payment_ledger_id'] as String, (row['amount_cents'] as num).toInt()),
    ];
  }

  @override
  Future<Set<String>> fetchWaitingCreditIds(String workspaceId) async {
    // Paged to the end: a list cut at the server's cap would offer a credit that waits.
    final rows = await fetchAllPages(
      table: 'invoice_match_payments',
      build: () => _client
          .from('invoice_match_payments')
          .select('id, credit_ledger_id, request:$_partRequest(status)')
          .eq('workspace_id', workspaceId)
          .not('credit_ledger_id', 'is', null)
          .eq('request.status', 'pending')
          .order('id', ascending: true),
    );
    return {for (final row in rows) row['credit_ledger_id'] as String};
  }

  @override
  Future<ReceiptDay?> creditReceiptDay({required String workspaceId, required String creditLedgerId}) async {
    final seen = <String>{};
    var id = creditLedgerId;
    ReceiptDay? day;
    // Up to the payment no match made: each step reads the one part that made this credit, and the days of what paid
    // it. A repeated id ends it.
    while (seen.add(id)) {
      final made = await _client
          .from('invoice_match_payments')
          .select('payment_ledger_id, payment:$_partPayment(occurred_on, created_at)')
          .eq('workspace_id', workspaceId)
          .eq('credit_ledger_id', id)
          .limit(1);
      if (made.isEmpty) break;
      id = made.first['payment_ledger_id'] as String;
      final payment = made.first['payment'];
      if (payment == null) return null;
      final entry = JsonReader.of(payment, context: 'payment of a credit');
      day = (occurredOn: entry.dateTimeOrNull('occurred_on'), createdAt: entry.dateTime('created_at'));
    }
    return day;
  }

  @override
  Future<List<String>> invoiceIssueReadiness({
    required String workspaceId,
    required String memberId,
    required String period,
    InvoiceKind kind = InvoiceKind.full,
    String? replacesId,
    String correctionReason = '',
  }) async {
    final answer = await _client.rpc<dynamic>(
      'invoice_issue_readiness',
      params: {
        'p_replaces': replacesId,
        'p_correction_reason': correctionReason,
        'p_workspace_id': workspaceId,
        'p_member_id': memberId,
        'p_period': period,
        'p_kind': kind.name,
      },
    );
    return [for (final key in answer as List) key as String];
  }

  @override
  Future<Map<String, InvoiceMatch>> fetchInvoiceMatches(
    String workspaceId,
  ) async {
    // #1885 — paged to the end, in a total order: the handoff's payments,
    // totals and digest are built from this, and a read cut at the
    // server's cap would shorten them without a word.
    final rows = await fetchAllPages(
      table: 'invoice_matches',
      build: () => _client
          .from('invoice_matches')
          .select(
            'invoice_id, paid_cents, resolution, note, status, '
            'payment_ledger_id, matched_at, by_name, writeoff_at, event_id',
          )
          .eq('workspace_id', workspaceId)
          .order('invoice_id', ascending: true),
    );
    return {
      for (final row in rows)
        row['invoice_id'] as String: invoiceMatchOf(
          JsonReader(row, context: 'invoice_matches'),
        ),
    };
  }

  @override
  Future<Map<String, List<CreditNoteRefund>>> fetchCreditNoteRefunds(String workspaceId) async => creditNoteRefundsByNote([
    for (final row in await fetchAllPages(
      table: 'credit_note_refunds',
      build: () => _client
          .from('credit_note_refunds')
          .select('id, invoice_id, amount_cents, paid_at, created_datetime, way, note, status, by_name')
          .eq('workspace_id', workspaceId)
          .order('id', ascending: true),
    ))
      creditNoteRefundOf(JsonReader(row, context: 'credit_note_refunds')),
  ]);

  @override
  Future<Map<String, List<TaxPointPayment>>> fetchInvoiceInstalments(
    String workspaceId,
  ) async {
    // #2355 — paged to the end like the matches: a declaration built
    // from a cut read would drop instalments without a word.
    final rows = await fetchAllPages(
      table: 'invoice_match_payments',
      build: () => _client
          .from('invoice_match_payments')
          .select('id, invoice_id, amount_cents, matched_at')
          .eq('workspace_id', workspaceId)
          .order('id', ascending: true),
    );
    final timezone = await workspaceTimezone(_client, workspaceId);
    return instalmentsByInvoice([
      for (final row in rows)
        invoiceInstalmentOf(JsonReader(row, context: 'invoice_match_payments'), timezone: timezone),
    ]);
  }

  @override
  Future<InvoiceSteps> fetchInvoiceSteps({required String workspaceId, required String customerId}) =>
      readInvoiceSteps(_client, workspaceId, customerId);

  @override
  Future<List<ReminderEvidence>> fetchReminderEvidence(String invoiceId) async {
    final rows = await _client.rpc<dynamic>(
      'invoice_reminder_evidence',
      params: {'p_invoice_id': invoiceId},
    );
    return [
      for (final row in (rows as List? ?? const []))
        ReminderEvidence.fromJson(Map<String, dynamic>.from(row as Map)),
    ];
  }

  @override
  Future<({List<InvoiceLine> lines, int totalCents})> previewInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
  }) async {
    final raw = await _client.rpc<dynamic>(
      'preview_invoice',
      params: {
        'p_workspace_id': workspaceId,
        'p_member_id': memberId,
        'p_period': period,
      },
    );
    return decodeInvoicePreview(raw);
  }

  @override
  Future<MonthPreviews> previewMonth({
    required String workspaceId,
    required String period,
    required List<String> memberIds,
  }) async {
    final Object? raw;
    try {
      raw = await _client.rpc<Object?>(
        'preview_invoices_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_period': period,
          'p_member_ids': memberIds,
        },
      );
    } catch (e, st) {
      if (serverErrorCode(e) != PgCode.pgrstFunctionNotFound) rethrow;
      TraceLogger.instance.warn('invoicing', 'this server computes the bills of a month one by one', error: e, stackTrace: st);
      return _previewOneByOne(workspaceId, period, memberIds);
    }
    return decodeMonthPreviews(raw);
  }

  /// The bills of [memberIds] on an installation that is not updated yet: one request after the other, so that a large
  /// business does not send all of them at the same moment.
  Future<MonthPreviews> _previewOneByOne(String workspaceId, String period, List<String> memberIds) async {
    final bills = <String, InvoicePreview>{};
    final failed = <String>{};
    for (final id in memberIds) {
      try {
        bills[id] = await previewInvoice(workspaceId: workspaceId, memberId: id, period: period);
      } on Object catch (e, st) {
        TraceLogger.instance.warn('invoicing', 'a bill of the month failed', error: e, stackTrace: st);
        failed.add(id);
      }
    }
    return (bills: bills, failed: failed, left: const <LeftMonth>[]);
  }

  @override
  Future<Map<String, ({int count, DateTime last})>> fetchInvoiceReminders(
    String workspaceId,
  ) async {
    // #2587 — paged to the end in a total order: one request is cut at the
    // server's cap, which made the reminder count and the latest date wrong.
    final rows = await fetchAllPages(
      table: 'invoice_reminders',
      build: () => _client
          .from('invoice_reminders')
          .select('id, invoice_id, sent_at')
          .eq('workspace_id', workspaceId)
          .order('id', ascending: true),
    );
    return foldInvoiceReminders(rows);
  }
}
