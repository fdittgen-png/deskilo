// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2591 C1 — the invoice and account reads are ports of their own: a
// consumer of one is built with a fake of that port alone, and the
// composed repository hands every call to the port it was given.
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/command_receipt.dart';
import 'package:deskilo/features/money/domain/invoice_queries.dart';
import 'package:deskilo/features/money/domain/invoice_steps.dart';
import 'package:deskilo/features/money/domain/reminder_evidence.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/reminder_evidence_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _InvoiceReads implements InvoiceQueries {
  final calls = <String>[];

  @override
  Future<ReceiptDay?> creditReceiptDay({required String workspaceId, required String creditLedgerId}) async => null;

  @override
  Future<CommandReceipt> invoiceCommandOutcome({
    required String workspaceId,
    required String requestId,
  }) async => const CommandReceipt(CommandReceiptState.notObserved);

  @override
  Future<List<ReminderEvidence>> fetchReminderEvidence(String invoiceId) async {
    calls.add('evidence:$invoiceId');
    return const [];
  }

  @override
  Future<Invoice?> fetchInvoice(String workspaceId, String invoiceId) async => null;

  @override
  Future<List<Invoice>> fetchInvoices(String workspaceId) async {
    calls.add('invoices:$workspaceId');
    return const [];
  }

  @override
  Future<List<(String, int)>> fetchConsumedPaymentIds(
    String workspaceId,
  ) async => const [];

  @override
  Future<Set<String>> fetchWaitingCreditIds(String workspaceId) async => const {};

  @override
  Future<({List<InvoiceLine> lines, int totalCents})> previewInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
  }) async {
    calls.add('preview:$memberId:$period');
    return (lines: const <InvoiceLine>[], totalCents: 0);
  }

  @override
  Future<MonthPreviews> previewMonth({
    required String workspaceId,
    required String period,
    required List<String> memberIds,
  }) async {
    calls.add('month:${memberIds.join(',')}:$period');
    return (bills: const <String, InvoicePreview>{}, failed: const <String>{}, left: const <LeftMonth>[]);
  }

  @override
  Future<List<String>> invoiceIssueReadiness({
    required String workspaceId,
    required String memberId,
    required String period,
    InvoiceKind kind = InvoiceKind.full,
    String? replacesId,
    String correctionReason = '',
  }) async => const [];

  @override
  Future<Map<String, List<CreditNoteRefund>>> fetchCreditNoteRefunds(String workspaceId) async => const {};

  @override
  Future<Map<String, InvoiceMatch>> fetchInvoiceMatches(
    String workspaceId,
  ) async => const {};

  @override
  Future<InvoiceSteps> fetchInvoiceSteps({required String workspaceId, required String customerId}) async =>
      const InvoiceSteps();

  @override
  Future<Map<String, List<TaxPointPayment>>> fetchInvoiceInstalments(
    String workspaceId,
  ) async => const {};

  @override
  Future<Map<String, ({int count, DateTime last})>> fetchInvoiceReminders(
    String workspaceId,
  ) async => const {};
}

void main() {
  test('a reminder-evidence consumer needs the invoice reads alone', () async {
    final reads = _InvoiceReads();
    final container = ProviderContainer(
      overrides: [invoiceQueriesProvider.overrideWithValue(reads)],
    );
    addTearDown(container.dispose);

    await container.read(reminderEvidenceProvider('inv-1').future);

    expect(reads.calls, ['evidence:inv-1']);
  });

}
