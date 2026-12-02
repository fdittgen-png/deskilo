// SPDX-License-Identifier: AGPL-3.0-or-later

/// Online-payment providers the create-payment-order Edge Function can
/// charge with (docs/design/payments-integration.md). Wire names match
/// the function's `provider` parameter — never rename.
enum PaymentProvider {
  paypal('paypal'),
  stripe('stripe'),
  mollie('mollie'),
  wero('wero');

  const PaymentProvider(this.wireName);

  final String wireName;

  static PaymentProvider? fromWire(String? name) => PaymentProvider.values
      .where((p) => p.wireName == name)
      .firstOrNull;
}

/// What the deployment can actually charge with: the providers whose
/// server secrets are configured, plus — for diagnostics — which env vars
/// each unconfigured provider still lacks.
class PaymentGatewayConfig {
  const PaymentGatewayConfig({
    required this.providers,
    this.missing = const {},
    this.claims = false,
    this.continuations = false,
    this.standalone = false,
  });

  /// #4165 — the function opens a payment of invoices without a month
  /// (`standalone: true` in its probe); an older one would read the missing
  /// month as an error, so such a selection is not paid through it.
  final bool standalone;

  /// #3556 — the business's payment function takes a payment's claim of
  /// invoices; an older one does not say, and a selection is not paid
  /// through it (it would drop the claim and pay the account).
  final bool claims;

  /// #4147 — the function resumes an existing claim without creating one.
  final bool continuations;

  /// Fully configured, offerable providers (possibly empty).
  final List<PaymentProvider> providers;

  /// provider wire name → missing server env vars. The owner-facing
  /// diagnostics dialog renders this so "not set up" is never a mystery.
  final Map<String, List<String>> missing;

  /// The payment Edge Function is not deployed at all (invoke 404) —
  /// modelled as a config with a sentinel so callers can name the fix.
  static const PaymentGatewayConfig notDeployed = PaymentGatewayConfig(
    providers: [],
    missing: {'functions': ['create-payment-order (not deployed)']},
  );
}

/// Result of starting an online payment.
class PaymentOrderStart {
  const PaymentOrderStart({
    this.approveUrl,
    this.orderId,
    this.missing = const [],
    this.alreadyPaid = false,
    this.claimed,
  });

  /// #3556 — how many invoices the function says the payment names; null
  /// from a function that does not say.
  final int? claimed;

  /// #2014 B — the retried request had already been paid: nothing to open.
  final bool alreadyPaid;

  /// The provider's hosted approval/checkout page; null when the provider
  /// is not configured on this deployment.
  final Uri? approveUrl;

  /// The provider's order/session/payment id (traceable in the webhook
  /// settlement and `payment_intents`).
  final String? orderId;

  /// Missing server env vars when [approveUrl] is null.
  final List<String> missing;

  bool get started => approveUrl != null;
}

/// A payment call the server answered with an error (provider refusal,
/// auth mismatch…). Carries the status + server detail so the trace log
/// pinpoints the failure.
class PaymentGatewayException implements Exception {
  const PaymentGatewayException(this.status, this.detail);

  final int status;
  final String detail;

  @override
  String toString() => 'PaymentGatewayException($status): $detail';
}

/// #4418 -- a config field of a payment provider, under the name sent to
/// `set_payment_credentials` (the Edge Function's field names).
enum PaymentConfigKey {
  clientId('client_id'),
  secret('secret'),
  env('env'),
  webhookId('webhook_id'),
  returnUrl('return_url'),
  secretKey('secret_key'),
  webhookSecret('webhook_secret'),
  apiKey('api_key');

  const PaymentConfigKey(this.wire);

  /// The name the Edge Function reads.
  final String wire;
}

/// One editable field of a provider's server config (owner UI).
class PaymentField {
  const PaymentField({
    required this.name,
    required this.secret,
    this.options,
  });

  /// Which field it is: the screen words it by this.
  final PaymentConfigKey name;

  /// The config key sent to `set_payment_credentials`.
  String get key => name.wire;

  /// Secret fields render obscured and are never read back — the status
  /// only reports whether they are set.
  final bool secret;

  /// When non-null, the field is a choice (e.g. PayPal sandbox/live).
  final List<String>? options;
}

/// The config fields each provider needs, in display order. Labels are
/// resolved in the UI from the [PaymentField.name].
const Map<PaymentProvider, List<PaymentField>> paymentProviderFields = {
  PaymentProvider.paypal: [
    PaymentField(name: PaymentConfigKey.clientId, secret: true),
    PaymentField(name: PaymentConfigKey.secret, secret: true),
    PaymentField(name: PaymentConfigKey.env, secret: false, options: ['sandbox', 'live']),
    PaymentField(name: PaymentConfigKey.webhookId, secret: true),
    PaymentField(name: PaymentConfigKey.returnUrl, secret: false),
  ],
  PaymentProvider.stripe: [
    PaymentField(name: PaymentConfigKey.secretKey, secret: true),
    PaymentField(name: PaymentConfigKey.webhookSecret, secret: true),
    PaymentField(name: PaymentConfigKey.returnUrl, secret: false),
  ],
  PaymentProvider.mollie: [
    PaymentField(name: PaymentConfigKey.apiKey, secret: true),
    PaymentField(name: PaymentConfigKey.returnUrl, secret: false),
  ],
  // Wero rides Mollie: same credentials (a Mollie API key with Wero
  // enabled) + return URL.
  PaymentProvider.wero: [
    PaymentField(name: PaymentConfigKey.apiKey, secret: true),
    PaymentField(name: PaymentConfigKey.returnUrl, secret: false),
  ],
};

/// Owner read-back of one provider's server config (never the secret
/// values — only whether they are set, plus the non-secret fields).
class PaymentProviderStatus {
  const PaymentProviderStatus({
    this.configured = false,
    this.publicFields = const {},
    this.secretKeysSet = const {},
  });

  final bool configured;

  /// Non-secret fields (return_url, env), echoed back for editing.
  final Map<String, String> publicFields;

  /// Names of the secret fields that currently hold a value.
  final Set<String> secretKeysSet;
}
