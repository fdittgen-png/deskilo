// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which server functions demand a signed-in caller at the gateway. The file that sets up a server carries the answer for
// each function, and supabase/config.toml says the same for the hosted servers.

/// Webhooks are called by the payment providers, not by a signed-in
/// member: they verify their own signatures and must not demand a JWT.
const Map<String, bool> functionVerifyJwt = {
  // The accounting target's sign-in redirect carries no JWT; the
  // state kept in Vault is its authority, and every POST action asks the
  // database with the caller's own token. Tested in
  // supabase/functions/accounting-connect/index_test.ts.
  'accounting-connect': false,
  'badge-signin': true,
  // A till board calls with the installation's public key; its own code
  // and secret are its authority, checked by the database functions only the
  // service role may call. Tested in supabase/functions/embedded-till/handler_test.ts.
  'embedded-till': true,
  // The person's own token is checked by the database that receives it; certified apps, which come later, bring none of
  // this project.
  'me-api': false,
  // The MCP endpoint verifies every bearer itself (auth.getUser,
  // delegated tokens only) before any handler, and serves anonymous
  // protected-resource metadata; the gateway's legacy check would refuse
  // both. Tested in supabase/functions/deskilo-mcp/index_test.ts.
  'deskilo-mcp': false,
  // Another installation posts identity statuses; the envelope's
  // HMAC is the authority, checked by federation_inbox_accept.
  'federation-inbox': false,
  // A business on another server; the envelope signed with the key of the link is the authority, checked by
  // business_inbox_accept.
  'business-inbox': false,
  // The database job through the gateway (the anon key) with the Vault secret in x-deskilo-outbox-secret, or a person's
  // own session to open an invitation or agree to one.
  'business-outbox': true,
  // A calendar client subscribes with the person's address and sends no token; the address is the authority,
  // known to me_calendar_feed_read_v1 as a hash only. Tested in supabase/functions/me-calendar-feed/handler_test.ts.
  'me-calendar-feed': false,
  // A cashier's own session asks for the sale's transaction; the business's TSE secrets stay with the
  // service role. Tested in supabase/functions/counter-tse-de/handler_test.ts.
  'counter-tse-de': true,
  'counter-journal-sign': true,
  'create-payment-order': true,
  // A manager's own session; the function checks manageBilling.
  'mollie-settlements': true,
  'mollie-webhook': false,
  'paypal-webhook': false,
  'send-e-invoice': true,
  // A buyer's own session; begin_purchase_order_send_v1 decides
  // who may send before the provider is reached.
  'send-purchase-order': true,
  // An issuer's own session; begin_invoice_email_v1 decides who
  // may send before the provider is reached.
  'send-invoice-email': true,
  'send-push': true,
  // An issuer's own session; begin_reminder_email_v1 decides who
  // may send before the provider is reached.
  'send-reminder-email': true,
  // The hourly database job through the gateway (the anon key);
  // the Vault secret in x-deskilo-poll-secret is its authority.
  'settlement-poll': true,
  // The hourly database job through the gateway (the anon key); the Vault
  // secret in x-deskilo-receive-secret is its authority.
  'receive-e-invoice': true,
  // The hourly database job through the gateway (the anon key);
  // the Vault secret in x-deskilo-reconcile-secret is its authority.
  'payment-reconcile': true,
  // The database's maintenance jobs through the gateway (the anon
  // key); the Vault secret in x-deskilo-maintenance-secret is its authority.
  'maintenance': true,
  'stripe-webhook': false,
  // A billing manager's own session; the database answers who
  // may ask before the registry is reached.
  'supplier-lookup': true,
  'vies-check': true,
};
