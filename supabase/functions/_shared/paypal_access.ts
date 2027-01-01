// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business needs so that a message of PayPal can be read: the app that asks PayPal, its secret, and the number of the
// webhook the message was sent to. What the business did not store comes from the installation.
export type PaypalConfig = Record<string, string>;

/** [stored] completed by the installation's own environment. */
export const withEnvironment = (stored: Record<string, string>, env: (name: string) => string | undefined): PaypalConfig => ({
  client_id: stored.client_id ?? env("PAYPAL_CLIENT_ID") ?? "",
  secret: stored.secret ?? env("PAYPAL_SECRET") ?? "",
  env: stored.env ?? env("PAYPAL_ENV") ?? "sandbox",
  webhook_id: stored.webhook_id ?? env("PAYPAL_WEBHOOK_ID") ?? "",
});

/** Whether [cfg] lacks a part without which PayPal cannot be asked about a
 * message, so that nobody can say whose it is or whether it is genuine. */
export const lacksAccess = (cfg: PaypalConfig): boolean => !cfg.webhook_id || !cfg.client_id || !cfg.secret;
