// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/paged_fetch.dart';
import '../../../core/data/released_call.dart';
import '../domain/payment_claims.dart';
import '../domain/payment_gateway_repository.dart';
import '../domain/payment_provider.dart';
import '../domain/payment_test_check.dart';
import '../domain/settlement_fetch.dart';

/// #2591 — online payments and their provider credentials, with its own client.
/// The bodies are the ones that lived in the money repository and its part
/// files.
class SupabasePaymentGatewayRepository implements PaymentGatewayRepository {
  SupabasePaymentGatewayRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<PaymentIntent>> fetchPaymentIntents(String workspaceId) async {
    // #1310 S2 — paged.
    final rows = await fetchAllPages(
      table: 'payment_intents',
      build: () => _client
          .from('payment_intents')
          .select()
          .eq('workspace_id', workspaceId)
          .order('created_at', ascending: false)
          .order('id', ascending: true),
    );
    return rows
        .map((row) => PaymentIntent.fromRow(Map<String, dynamic>.from(row)))
        .toList();
  }

  @override
  Future<List<PaymentIntent>> fetchReversalsAwaitingReview(String workspaceId) async {
    // The same two conditions as PaymentIntent.awaitsReview.
    final rows = await fetchAllPages(
      table: 'payment_intents',
      build: () => _client
          .from('payment_intents')
          .select()
          .eq('workspace_id', workspaceId)
          .eq('status', PaymentIntentStatus.reversed.wire)
          .isFilter('reversal_reviewed_at', null)
          .order('created_at', ascending: false)
          .order('id', ascending: true),
    );
    return [for (final row in rows) PaymentIntent.fromRow(row)];
  }

  /// The read of the payments with their records; [older] answers for a server without it.
  Future<T> _reports<T>(Map<String, Object?> params, T Function(List<ReportedPayment>) found, Future<T> Function() older) =>
      callOrReleased(
        _client,
        function: 'payment_adjustments_v1',
        call: () async {
          final answer = await _client.rpc<Object?>('payment_adjustments_v1', params: params);
          return found([for (final p in answer as List? ?? const []) ReportedPayment.fromJson(JsonReader.of(p))]);
        },
        released: older,
      );

  @override
  Future<WaitingReports> fetchWaitingReports(String workspaceId) => _reports(
    {'p_workspace_id': workspaceId},
    WaitingReports.new,
    () async => WaitingReports.older(await fetchReversalsAwaitingReview(workspaceId)),
  );

  @override
  Future<List<ReportedPayment>> fetchPaymentReports(String workspaceId) =>
      _reports({'p_workspace_id': workspaceId, 'p_all': true}, (all) => all, () async => const []);

  @override
  Future<ReportedPayment?> fetchPaymentReport(String workspaceId, String intentId) =>
      _reports({'p_workspace_id': workspaceId, 'p_intent_id': intentId}, (all) => all.firstOrNull, () async => null);

  @override
  Future<ReportedPayment> sayWhatItWas(PaymentAdjustment record, AdjustmentStatement statement) async {
    final what = statement.what;
    final answer = await _client.rpc<Object?>(
      'payment_adjustment_say_v1',
      params: {
        'p_adjustment_id': record.id,
        'p_what': what?.wire,
        'p_seen_state': record.stateWire,
        if (what == AdjustmentWhat.creditNote) 'p_credit_note_id': statement.creditNoteId,
        if (what == AdjustmentWhat.refund) 'p_refund_id': statement.refundId,
        if (what == AdjustmentWhat.words) 'p_sentence': statement.sentence.trim(),
        if (AdjustmentStatement.asksOwes(record, what)) 'p_owes': statement.owes?.name,
      },
    );
    return ReportedPayment.fromJson(JsonReader.of(answer));
  }

  @override
  Future<void> reviewPaymentReversal(String intentId) => _client.rpc<void>(
    'review_payment_reversal_v1',
    params: {'p_intent_id': intentId},
  );

  @override
  Future<PaymentGatewayConfig> fetchPaymentConfig(String workspaceId) async {
    final data = await _invokePayments({
      'action': 'config',
      'workspace_id': workspaceId,
    });
    if (data == null) return PaymentGatewayConfig.notDeployed;
    final providers = [
      for (final name in (data['providers'] as List? ?? const []))
        ?PaymentProvider.fromWire(name as String?),
    ];
    final missing = {
      for (final entry in (data['missing'] as Map? ?? const {}).entries)
        entry.key as String: [
          for (final v in (entry.value as List? ?? const [])) v as String,
        ],
    };
    return PaymentGatewayConfig(
      providers: providers,
      missing: missing,
      claims: data['claims'] == true,
      continuations: data['continuations'] == true,
      standalone: data['standalone'] == true,
    );
  }

  @override
  Future<Map<PaymentProvider, PaymentProviderStatus>> fetchPaymentGatewayStatus(
    String workspaceId,
  ) async {
    final result = await _client.rpc<dynamic>(
      'payment_credentials_status',
      params: {'p_workspace_id': workspaceId},
    ) as Map<String, dynamic>;
    final out = <PaymentProvider, PaymentProviderStatus>{};
    for (final entry in result.entries) {
      final provider = PaymentProvider.fromWire(entry.key);
      if (provider == null) continue;
      final v = entry.value as Map<String, dynamic>;
      out[provider] = PaymentProviderStatus(
        configured: v['configured'] as bool? ?? false,
        publicFields: {
          for (final e in (v['public'] as Map? ?? const {}).entries)
            e.key as String: e.value as String,
        },
        secretKeysSet: {
          for (final k in (v['secret_keys'] as List? ?? const [])) k as String,
        },
      );
    }
    return out;
  }

  @override
  Future<PaymentTestCheck> testPaymentKeys(String workspaceId) async =>
      PaymentTestCheck.fromJson(
        await _client.rpc<Object?>(
          'payment_test_check',
          params: {'p_workspace_id': workspaceId},
        ),
      );

  @override
  Future<void> setPaymentCredentials(
    String workspaceId,
    PaymentProvider provider,
    Map<String, String> config,
  ) async {
    await _client.rpc<dynamic>(
      'set_payment_credentials',
      params: {
        'p_workspace_id': workspaceId,
        'p_provider': provider.wireName,
        'p_config': config,
      },
    );
  }

  @override
  Future<void> clearPaymentProvider(
    String workspaceId,
    PaymentProvider provider,
  ) async {
    await _client.rpc<dynamic>(
      'clear_payment_provider',
      params: {'p_workspace_id': workspaceId, 'p_provider': provider.wireName},
    );
  }

  @override
  Future<PaymentOrderStart> createPaymentOrder({
    required PaymentProvider provider,
    required String workspaceId,
    required String memberId,
    required int amountCents,
    required String currencyCode,
    required String period,
    String? requestId,
  }) => _order({
    'provider': provider.wireName,
    'workspace_id': workspaceId,
    'member_id': memberId,
    'amount_cents': amountCents,
    'currency': currencyCode,
    'period': period,
    'request_id': ?requestId,
  });

  @override
  Future<PaymentOrderStart> createClaimOrder({
    required PaymentProvider provider,
    required String workspaceId,
    required String memberId,
    required String currencyCode,
    required InvoiceClaim claim,
    String? requestId,
  }) => _order({
    'provider': provider.wireName,
    'workspace_id': workspaceId,
    'member_id': memberId,
    'amount_cents': claim.amountCents,
    'currency': currencyCode,
    // #4165 — a payment of invoices without a month names none and asks
    // the function to date it (it requires the request id and the invoices).
    if (claim.standalone) 'standalone': true else 'period': claim.period,
    'request_id': ?requestId,
    'invoice_ids': claim.invoiceIds,
  });

  @override
  Future<PaymentOrderStart> resumeClaimOrder({
    required String workspaceId,
    required String memberId,
    required String paymentId,
  }) => _order({
    'action': 'continue', 'workspace_id': workspaceId, 'payment_id': paymentId,
  });

  /// One payment order from its request body.
  Future<PaymentOrderStart> _order(Map<String, Object?> body) async {
    final data = await _invokePayments(body);
    if (data == null) {
      return const PaymentOrderStart(
        missing: ['create-payment-order (not deployed)'],
      );
    }
    if (data['status'] == 'not_configured') {
      return PaymentOrderStart(
        missing: [
          for (final v in (data['missing'] as List? ?? const [])) v as String,
        ],
      );
    }
    if (data['status'] == 'paid') {
      return PaymentOrderStart(
        alreadyPaid: true,
        orderId: data['order_id'] as String?,
      );
    }
    final approveUrl = data['approve_url'];
    if (approveUrl is! String || approveUrl.isEmpty) {
      throw PaymentGatewayException(500, 'no approve_url in $data');
    }
    final claimed = data['claimed'];
    return PaymentOrderStart(
      approveUrl: Uri.parse(approveUrl),
      orderId: data['order_id'] as String?,
      claimed: claimed is int ? claimed : null,
    );
  }

  @override
  Future<SettlementFetch> fetchProviderSettlements(
    String workspaceId,
    PaymentProvider provider,
  ) async {
    if (provider != PaymentProvider.mollie) {
      throw PaymentGatewayException(
        400,
        '${provider.wireName} has no settlements to fetch',
      );
    }
    try {
      final response = await _client.functions.invoke(
        'mollie-settlements',
        body: {'workspace_id': workspaceId},
      );
      final data = response.data;
      final map = data is Map ? data : const <Object?, Object?>{};
      return SettlementFetch(
        imported: (map['imported'] as num?)?.toInt() ?? 0,
        unchanged: (map['unchanged'] as num?)?.toInt() ?? 0,
        skipped: (map['skipped'] as num?)?.toInt() ?? 0,
      );
    } on FunctionException catch (e, st) {
      // trace-exempt: not silent — rethrown as PaymentGatewayException via
      // throwWithStackTrace; the caller's runGuarded traces it.
      if (e.details case {'code': DkCode.dkt05}) {
        // a refusal the app has words for keeps its code
        Error.throwWithStackTrace(const PostgrestException(message: 'chosen date', code: DkCode.dkt05), st);
      }
      Error.throwWithStackTrace(
        PaymentGatewayException(
          e.status,
          e.details?.toString() ?? e.reasonPhrase ?? 'function error',
        ),
        st,
      );
    }
  }

  /// Invokes the payment Edge Function, mapping an undeployed function
  /// (404) to a recognisable state instead of a crash.
  Future<Map<String, dynamic>?> _invokePayments(
    Map<String, dynamic> body,
  ) async {
    try {
      final response = await _client.functions.invoke(
        'create-payment-order',
        body: body,
      );
      final data = response.data;
      return data is Map ? Map<String, dynamic>.from(data) : null;
    } on FunctionException catch (e, st) {
      if (e.status == 404) return null; // function not deployed
      // #3556 — the business's server refused the payment's claim: nothing
      // was charged; the screen names the refusal by its code.
      final details = e.details;
      if (e.status == 409 &&
          details is Map &&
          details['error'] == 'claim_refused') {
        final refusal = ClaimRefusal.of(details['code'] as String?);
        // trace-exempt: rethrown as the refusal the screen names
        if (refusal != null) Error.throwWithStackTrace(ClaimRefused(refusal), st);
      }
      // trace-exempt: not silent — rethrown as PaymentGatewayException via
      // throwWithStackTrace; the caller's runGuarded traces it.
      Error.throwWithStackTrace(
        PaymentGatewayException(
          e.status,
          e.details?.toString() ?? e.reasonPhrase ?? 'function error',
        ),
        st,
      );
    }
  }
}
