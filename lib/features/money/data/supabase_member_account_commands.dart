// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/connection_outcome.dart';
import '../../../core/data/retry.dart';
import '../domain/member_account_commands.dart';
import '../domain/payment_claims.dart';
import '../domain/payment_method.dart';

/// #2591 — payments, service charges, packages and usage requests recorded
/// against a member, with its own client. The bodies are the ones that lived in
/// the money repository and its part files.
class SupabaseMemberAccountCommands implements MemberAccountCommands {
  SupabaseMemberAccountCommands(this._client);

  final SupabaseClient _client;

  /// One request id per confirmation (#4321). A declaration whose answer
  /// was lost is sent again under the id of its first attempt, so the
  /// server answers the one declaration it made. The id is forgotten once
  /// the server has answered, accepted or refused: the next confirmation
  /// of the same words is a new payment. The error page of a gateway is no
  /// answer of the server's.
  final Map<String, String> _attempts = {};

  /// Sends one declaration under the request id of [key], its content as one
  /// text, and keeps that id until the server itself has answered.
  Future<String> _declared(
    String key,
    Map<String, Object?> params, {
    String function = 'record_payment',
  }) async {
    final id = _attempts.putIfAbsent(key, newRequestId);
    try {
      final result = await _client.rpc<Object?>(
        function,
        params: {...params, 'p_request_id': id},
      );
      _attempts.remove(key);
      return result! as String;
    } on PostgrestException catch (e, st) {
      // trace-exempt: carried on with its stack; the caller reads its refusal
      if (!leftOutcomeUnknown(e)) _attempts.remove(key);
      Error.throwWithStackTrace(e, st);
    }
    // Any other failure is a lost answer: the id stays for the next try.
  }

  @override
  Future<String> recordPayment({
    required String workspaceId,
    required String memberId,
    required int amountCents,
    String note = '',
    PaymentMethod? method,
    DateTime? paidOn,
    String? period,
  }) async {
    // 0070 — a date, not a timestamp: what matters is the DAY the money
    // moved, in the payer's own calendar.
    final day = paidOn == null ? null : isoDay(paidOn);
    final params = {
      'p_workspace_id': workspaceId,
      'p_member_id': memberId,
      'p_amount_cents': amountCents,
      'p_note': note,
      'p_method': method?.wireName ?? '',
      'p_paid_on': day,
      'p_period': period,
    };
    return _declared(params.values.join('|'), params);
  }

  @override
  Future<String> declareInvoicesPaid({
    required String workspaceId,
    required String memberId,
    required InvoiceClaim claim,
  }) async {
    final ids = [...claim.invoiceIds]..sort();
    if (claim.standalone) {
      // #4165 — invoices without a month, to the subject named, under the
      // request id its first attempt took (a lost answer is sent again as
      // the same declaration, never a second one).
      return _claimed(
        () => _declared(
          [workspaceId, memberId, claim.amountCents, 'standalone', ...ids].join('|'),
          {
            'p_workspace_id': workspaceId,
            'p_financial_subject_id': memberId,
            'p_amount_cents': claim.amountCents,
            'p_note': '',
            'p_method': '',
            'p_paid_on': _dayOf(claim.paidOn),
            'p_invoice_ids': claim.invoiceIds,
          },
          function: 'record_standalone_payment_v1',
        ),
      );
    }
    return _claimed(
      () => _declared(
        [workspaceId, memberId, claim.amountCents, claim.period, ...ids].join('|'),
        {
          'p_workspace_id': workspaceId,
          'p_member_id': memberId,
          'p_amount_cents': claim.amountCents,
          'p_note': '',
          'p_method': '',
          'p_paid_on': _dayOf(claim.paidOn),
          'p_period': claim.period,
          'p_invoice_ids': claim.invoiceIds,
        },
      ),
    );
  }

  @override
  Future<void> withdrawPaymentClaim({
    required String workspaceId,
    required String paymentId,
  }) => _claimed(
    () => _client.rpc<void>(
      'withdraw_payment_claim',
      params: {'p_intent': paymentId},
    ),
  );

  @override
  Future<void> withdrawPaymentDeclaration({
    required String workspaceId,
    required String eventId,
  }) => _claimed(
    () => _client.rpc<void>(
      'withdraw_payment_declaration',
      params: {'p_event': eventId},
    ),
  );

  /// A claim the server refused, as its refusal (0797's DKC codes).
  Future<T> _claimed<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PostgrestException catch (e, st) {
      // trace-exempt: rethrown as the refusal the screen names, or as is
      final refusal = ClaimRefusal.of(e.code);
      if (refusal == null) rethrow;
      Error.throwWithStackTrace(ClaimRefused(refusal), st);
    }
  }

  @override
  Future<String> recordServiceCharge(ServiceChargeRequest charge) async {
    // #5143 — one request id per entry: a retry after a lost answer gets the
    // first charge; a price other than the one shown files nothing and is
    // refused with the price that applies (see changedUnitPrice).
    final answer = await retryTransient(
      'record_service_charge',
      () => _client.rpc<dynamic>(
        'record_service_charge_v1',
        params: {
          'p_workspace_id': charge.workspaceId,
          'p_request_id': charge.requestId,
          'p_subject_member_id': charge.subjectMemberId,
          'p_service_id': charge.serviceId,
          'p_quantity': charge.quantity,
          'p_period': charge.period,
          'p_expected_unit_cents': charge.expectedUnitCents,
        },
      ),
    );
    return (answer as Map)['id'] as String;
  }

  @override
  Future<String> buyPackage(String workspaceId, String packageId) async {
    // #4674 — one request id per purchase, drawn once: a retry after a lost answer gets the first package.
    final requestId = newRequestId();
    final answer = await retryTransient(
      'buy_package',
      () => _client.rpc<dynamic>(
        'buy_package_once',
        params: {'p_workspace_id': workspaceId, 'p_package_id': packageId, 'p_request_id': requestId},
      ),
    );
    return (answer as Map)['id'] as String;
  }

  @override
  Future<String> requestUsageCorrection(
    String recordId, {
    String reason = '',
  }) async {
    final id = await _client.rpc<dynamic>(
      'request_usage_correction',
      params: {'p_record_id': recordId, 'p_reason': reason},
    );
    return id as String;
  }

  @override
  Future<String> requestUsageRecordDelete(
    String recordId, {
    String reason = '',
    required String requestId,
  }) async {
    final id = await _client.rpc<dynamic>(
      'request_usage_record_delete',
      params: {'p_record_id': recordId, 'p_reason': reason, 'p_request_id': requestId},
    );
    return id as String;
  }
}

/// #5212 — a declared day as the server's `date` reads it (`yyyy-MM-dd`);
/// null leaves the server's today.
String? _dayOf(DateTime? day) => day == null ? null : isoDay(day);
