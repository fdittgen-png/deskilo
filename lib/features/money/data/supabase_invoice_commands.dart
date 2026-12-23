// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/app_failure_from.dart';
import '../../../core/data/retry.dart';
import '../../../core/validation/pending_validation.dart';
import '../domain/billing_rules.dart';
import '../domain/command_receipt.dart';
import '../domain/invoice_commands.dart';
import '../domain/invoice_payment.dart';
import 'supabase_invoice_action_commands.dart';

/// #2591 C3 — the invoice commands, with their own client. The bodies are
/// the ones that lived in the money repository's part files: the same RPCs,
/// the same pending/applied answers, no retry of a write.
class SupabaseInvoiceCommands implements InvoiceCommands {
  SupabaseInvoiceCommands(this._client);

  final SupabaseClient _client;

  @override
  Future<String> createInvoice({
    required String workspaceId,
    required String memberId,
    required String period,
    String? replacesId,
    bool detailed = false,
    InvoiceKind kind = InvoiceKind.full,
    String buyerReference = '',
    String purchaseOrder = '',
    String correctionReason = '',
  }) async {
    // #982 — a replacement is a correction of a document of record and
    // issues directly; a new invoice goes through the policy, which
    // holds it (pending) or applies it at once.
    if (replacesId != null) {
      final id = await _client.rpc<dynamic>(
        'create_invoice',
        params: {
          'p_workspace_id': workspaceId,
          'p_member_id': memberId,
          'p_period': period,
          'p_replaces': replacesId,
          'p_detailed': detailed,
          'p_buyer_reference': buyerReference,
          'p_purchase_order': purchaseOrder,
          'p_kind': kind.name,
          'p_correction_reason': correctionReason,
        },
      );
      return id as String;
    }
    final answer = await _client.rpc<dynamic>(
      'request_invoice_issue',
      params: {
        'p_workspace_id': workspaceId,
        'p_member_id': memberId,
        'p_period': period,
        'p_kind': kind.name,
        'p_detailed': detailed,
        'p_allow_zero': false,
        'p_buyer_reference': buyerReference.isEmpty ? null : buyerReference,
        'p_purchase_order': purchaseOrder.isEmpty ? null : purchaseOrder,
      },
    );
    return applyOrPending(answer);
  }

  @override
  Future<String> issueInvoiceWithReceipt(InvoiceIssueCommand command) async {
    final answer = await _client.rpc<Object?>(
      'request_invoice_issue_v1',
      params: {
        'p_workspace_id': command.workspaceId,
        'p_member_id': command.memberId,
        'p_period': command.period,
        'p_request_id': command.requestId,
        'p_kind': command.kind.name,
        'p_detailed': command.detailed,
        'p_allow_zero': false,
        'p_buyer_reference':
            command.buyerReference.isEmpty ? null : command.buyerReference,
        'p_purchase_order':
            command.purchaseOrder.isEmpty ? null : command.purchaseOrder,
      },
    );
    return applyOrPending(answer);
  }

  @override
  Future<void> voidInvoice(String invoiceId) async {
    await _client
        .rpc<dynamic>(
          'request_invoice_void',
          params: {'p_invoice_id': invoiceId},
        )
        .then(applyOrPendingVoid);
  }

  @override
  Future<void> remindInvoice(String invoiceId) async {
    await _client.rpc<void>(
      'record_invoice_reminder',
      params: {'p_invoice_id': invoiceId},
    );
  }

  @override
  Future<void> settleCreditInvoice(String invoiceId, {String note = ''}) async {
    // #982 — through the refund policy.
    final answer = await _client.rpc<dynamic>(
      'request_refund',
      params: {'p_invoice_id': invoiceId, 'p_note': note},
    );
    applyOrPendingVoid(answer);
  }

  @override
  Future<String> settleInvoices({
    required String workspaceId,
    required String memberId,
    required List<String> invoiceIds,
    String note = '',
  }) async {
    // #5143 — through the once-only command: one request id per call, kept
    // by the retry of a lost answer, so a retry settles nothing twice.
    final requestId = newRequestId();
    return retryTransient(
      'settle_invoices',
      () => SupabaseInvoiceActionCommands(_client).settleInvoicesOnce(
        workspaceId: workspaceId,
        memberId: memberId,
        invoiceIds: invoiceIds,
        requestId: requestId,
        note: note,
      ),
    );
  }

  @override
  Future<void> matchInvoice({
    required String invoiceId,
    required String paymentLedgerId,
    required MatchResolution resolution,
    String note = '',
    int? amountCents,
  }) async {
    await _client.rpc<void>(
      'match_invoice',
      params: {
        'p_invoice_id': invoiceId,
        'p_payment_ledger_id': paymentLedgerId,
        'p_resolution': resolution.wire,
        'p_note': note,
        // Only when given: an installation before 0717 has no fifth
        // parameter, and every match there must keep working (#3671).
        'p_amount_cents': ?amountCents,
      },
    );
  }

  @override
  Future<InvoicePaymentTaken> takeInvoicePayment(InvoicePaymentRequest payment) async {
    try {
      return InvoicePaymentTaken.fromJson(await _client.rpc<Object?>('take_invoice_payment_v1', params: {
        'p_workspace_id': payment.workspaceId,
        'p_invoice_id': payment.invoiceId,
        'p_amount_cents': payment.amountCents,
        'p_method': payment.method.wireName,
        'p_paid_on': switch (payment.paidOn) { null => null, final day => isoDay(day) },
        'p_note': payment.note,
        'p_request_id': payment.requestId,
      }));
    } catch (e, st) {
      // trace-exempt: rethrown as the failure the page reads
      Error.throwWithStackTrace(appFailureFrom(e), st);
    }
  }

  @override
  Future<PaymentApplied> applyPaymentToInvoices({
    required String workspaceId,
    required String paymentLedgerId,
    required List<PaymentAllocation> allocations,
    String note = '',
  }) async {
    final answer = await _client.rpc<Object?>(
      'apply_payment_to_invoices',
      params: {
        'p_workspace_id': workspaceId,
        'p_payment_ledger_id': paymentLedgerId,
        'p_allocations': [
          for (final a in allocations)
            {'invoice_id': a.invoiceId, 'amount_cents': a.amountCents},
        ],
        'p_note': note,
      },
    );
    return PaymentApplied.fromJson(answer);
  }

  @override
  Future<List<InvoiceCapacity>> paymentInvoiceCapacity({
    required String workspaceId,
    required String paymentLedgerId,
  }) async {
    final answer = await _client.rpc<Object?>(
      'payment_invoice_capacity_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_payment_ledger_id': paymentLedgerId,
      },
    );
    return [
      for (final row in answer is List ? answer : const <Object?>[])
        InvoiceCapacity.fromJson(row),
    ];
  }
}
