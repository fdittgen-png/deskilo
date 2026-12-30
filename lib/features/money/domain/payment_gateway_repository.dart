// SPDX-License-Identifier: AGPL-3.0-or-later
import 'payment_adjustment.dart';
import 'payment_claims.dart';
import 'payment_intent.dart';
import 'payment_provider.dart';
import 'payment_test_check.dart';
import 'reported_payment.dart';
import 'settlement_fetch.dart';

/// #2591 — online payments: the attempts, which providers the workspace
/// can charge with, the owner's credentials, and starting a checkout.
abstract interface class PaymentGatewayRepository {
  /// All online-payment attempts of the workspace (0045) — the export's
  /// online-payments rows. Admin-readable by the 0045 policy.
  Future<List<PaymentIntent>> fetchPaymentIntents(String workspaceId);

  /// The reversed payments of the workspace nobody has looked at yet, newest
  /// first. The server selects them, so the answer stays small however many
  /// payments there are.
  Future<List<PaymentIntent>> fetchReversalsAwaitingReview(String workspaceId);

  /// The payments of [workspaceId] with a refund, a dispute or a fee nobody has explained yet; a server that does not
  /// keep the single records answers the reversed payments, as [fetchReversalsAwaitingReview] does.
  Future<WaitingReports> fetchWaitingReports(String workspaceId);

  /// The payments of [workspaceId] their provider reported something about, the last 200, newest first; none from a
  /// server that does not keep the records.
  Future<List<ReportedPayment>> fetchPaymentReports(String workspaceId);

  /// One payment with its records; null where the reader may not see it or the server does not keep them.
  Future<ReportedPayment?> fetchPaymentReport(String workspaceId, String intentId);

  /// Says of [record] what it was and answers its payment as it is now. Nothing is booked. Refused with DKW02 when the
  /// provider changed the record after it was read.
  Future<ReportedPayment> sayWhatItWas(PaymentAdjustment record, AdjustmentStatement statement);

  /// #3925 — marks a payment the provider reversed as looked at by someone
  /// who sees the finances (RPC `review_payment_reversal_v1`); refused for
  /// anyone else and for a payment that was not reversed.
  Future<void> reviewPaymentReversal(String intentId);

  /// Which online-payment providers this WORKSPACE can charge with
  /// (create-payment-order's config probe) — plus per-provider missing
  /// config fields for the owner diagnostics. An undeployed function maps
  /// to [PaymentGatewayConfig.notDeployed], never a throw.
  Future<PaymentGatewayConfig> fetchPaymentConfig(String workspaceId);

  /// Owner-only: the per-provider server-config status (configured flag,
  /// non-secret fields, which secret fields are set — never their values).
  Future<Map<PaymentProvider, PaymentProviderStatus>> fetchPaymentGatewayStatus(
    String workspaceId,
  );

  /// Owner-only: what a member's checkout would do with the keys
  /// [workspaceId] holds (RPC `payment_test_check`), read without a
  /// payment; refused while online payments are off.
  Future<PaymentTestCheck> testPaymentKeys(String workspaceId);

  /// Owner-only: merge [config] into a provider's server credentials
  /// (blank fields keep existing values). Secrets go to the deny-all
  /// payment_credentials table via an owner-gated RPC.
  Future<void> setPaymentCredentials(
    String workspaceId,
    PaymentProvider provider,
    Map<String, String> config,
  );

  /// #3504 -- reads the provider's settlements ON DEMAND (Mollie reports its
  /// payouts and costs on settlements) and records each paid one as a payout
  /// with its period costs. Answers what the recorder decided and the reports
  /// waiting for review (#3510). Billing managers only, with online payments
  /// on.
  Future<SettlementFetch> fetchProviderSettlements(
    String workspaceId,
    PaymentProvider provider,
  );

  /// Owner-only: remove a provider's server credentials entirely.
  Future<void> clearPaymentProvider(
    String workspaceId,
    PaymentProvider provider,
  );

  /// #4147 — resumes an existing own claim on this repository's host.
  /// The server reads its original request and money facts; none are rebuilt
  /// from the current balance or workspace settings.
  Future<PaymentOrderStart> resumeClaimOrder({
    required String workspaceId,
    required String memberId,
    required String paymentId,
  });

  /// Starts an online payment with [provider] for [amountCents] of the
  /// member's bill (docs/design/payments-integration.md). Returns the
  /// provider's approval URL + order id, or a not-configured result naming
  /// the missing server env vars. Throws [PaymentGatewayException] on
  /// provider/auth errors so traces carry the server detail.
  ///
  /// [requestId] (#2014 B) names the attempt: a retry with the same id is
  /// answered from the intent it already opened, never a second order.
  /// A request that was already paid answers [PaymentOrderStart.alreadyPaid].
  Future<PaymentOrderStart> createPaymentOrder({
    required PaymentProvider provider,
    required String workspaceId,
    required String memberId,
    required int amountCents,
    required String currencyCode,
    required String period,
    String? requestId,
  });

  /// #3556 — a payment of exactly the invoices of [claim], as
  /// [createPaymentOrder] otherwise; the server refuses a claim it cannot
  /// take with [ClaimRefused].
  Future<PaymentOrderStart> createClaimOrder({
    required PaymentProvider provider,
    required String workspaceId,
    required String memberId,
    required String currencyCode,
    required InvoiceClaim claim,
    String? requestId,
  });
}
