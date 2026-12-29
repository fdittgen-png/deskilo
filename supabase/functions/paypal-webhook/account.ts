// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business's PayPal account as the webhook uses it: its configuration (table
// first, env fallback), its access token, and PayPal's own answer whether a
// message was sent for the business's webhook.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { configOf } from "../_shared/webhook_guard.ts";
import { paypalApi } from "../_shared/providers.ts";

type Row = Record<string, unknown>;
export type PaypalConfig = Record<string, string>;

/** [stored] completed by the installation's own environment. */
export const withEnvironment = (stored: Record<string, string>, env: (name: string) => string | undefined): PaypalConfig => ({
  client_id: stored.client_id ?? env("PAYPAL_CLIENT_ID") ?? "",
  secret: stored.secret ?? env("PAYPAL_SECRET") ?? "",
  env: stored.env ?? env("PAYPAL_ENV") ?? "sandbox",
  webhook_id: stored.webhook_id ?? env("PAYPAL_WEBHOOK_ID") ?? "",
});

/** The configuration of the business [workspaceId]; a failed read throws. */
export const paypalConfig = async (
  admin: SupabaseClient,
  workspaceId: string,
  env: (name: string) => string | undefined,
): Promise<PaypalConfig> =>
  withEnvironment(
    configOf(
      await admin
        .from("payment_credentials")
        .select("config")
        .eq("workspace_id", workspaceId)
        .eq("provider", "paypal")
        .maybeSingle(),
    ),
    env,
  );

/** PayPal did not answer a question about an account. [refused]: it will answer
 * the same next time, for instance to a secret that was changed. */
export class PaypalUnanswered extends Error {
  constructor(what: string, readonly status: number) {
    super(`paypal ${what} ${status}`);
  }
  get refused(): boolean {
    return this.status >= 400 && this.status < 500 && this.status !== 408 && this.status !== 429;
  }
}

/** An access token of the account [cfg]. */
async function accessToken(cfg: PaypalConfig, fetchFn: typeof fetch): Promise<string> {
  const auth = btoa(`${cfg.client_id}:${cfg.secret}`);
  const res = await fetchFn(`${paypalApi(cfg.env)}/v1/oauth2/token`, {
    method: "POST",
    headers: {
      Authorization: `Basic ${auth}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: "grant_type=client_credentials",
  });
  if (!res.ok) throw new PaypalUnanswered("oauth", res.status);
  return (await res.json()).access_token;
}

/** Asks PayPal whether the message with [headers] and [event] was sent for the
 * webhook of [cfg], and answers its token with PayPal's word. Throws when PayPal
 * does not answer: an outage of the verifier is not a verification. */
export async function verifyMessage(
  cfg: PaypalConfig,
  headers: Headers,
  event: Row,
  fetchFn: typeof fetch,
): Promise<{ token: string; status: unknown }> {
  const token = await accessToken(cfg, fetchFn);
  const res = await fetchFn(
    `${paypalApi(cfg.env)}/v1/notifications/verify-webhook-signature`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        transmission_id: headers.get("paypal-transmission-id"),
        transmission_time: headers.get("paypal-transmission-time"),
        cert_url: headers.get("paypal-cert-url"),
        auth_algo: headers.get("paypal-auth-algo"),
        transmission_sig: headers.get("paypal-transmission-sig"),
        webhook_id: cfg.webhook_id,
        webhook_event: event,
      }),
    },
  );
  if (!res.ok) throw new PaypalUnanswered("verify", res.status);
  return { token, status: (await res.json()).verification_status };
}
