// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business's PayPal account as the webhook uses it: its configuration (table
// first, env fallback), its access token, and PayPal's own answer whether a
// message was sent for the business's webhook.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2.121.0";
import { configOf } from "../_shared/webhook_guard.ts";
import { PROVIDER_CALL_TIMEOUT_MS } from "../_shared/limits.ts";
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

/** Whether [cfg] lacks a part without which PayPal cannot be asked about a
 * message, so that nobody can say whose it is or whether it is genuine. */
export const lacksAccess = (cfg: PaypalConfig): boolean => !cfg.webhook_id || !cfg.client_id || !cfg.secret;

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

/** How old a message may be. PayPal goes on delivering one for three days; the
 * fourth is for a time that names the first delivery and a clock that is off. */
const MESSAGE_LIFETIME_MS = 4 * 24 * 60 * 60 * 1000;
/** How far PayPal's clock may be ahead of this one. */
const CLOCK_AHEAD_MS = 5 * 60 * 1000;

/** Whether [url] is an address PayPal keeps its certificates at. */
function isPaypalAddress(url: string): boolean {
  try {
    const { protocol, hostname } = new URL(url);
    return protocol === "https:" && (hostname === "paypal.com" || hostname.endsWith(".paypal.com"));
  } catch {
    // handled: what is no address is none of PayPal's.
    return false;
  }
}

/** Whether [headers] hold every part of a signature PayPal could verify at the
 * time [now]. It says nothing of who sent the message: only PayPal does. */
export function carriesSignature(headers: Headers, now: number): boolean {
  const parts = ["paypal-transmission-id", "paypal-transmission-time", "paypal-transmission-sig", "paypal-cert-url", "paypal-auth-algo"];
  if (!parts.every((name) => headers.get(name))) return false;
  const age = now - Date.parse(headers.get("paypal-transmission-time")!);
  // a time nobody can read is not a number, and no comparison holds for it
  return age >= -CLOCK_AHEAD_MS && age <= MESSAGE_LIFETIME_MS && isPaypalAddress(headers.get("paypal-cert-url")!);
}

/** PayPal did not answer a question about an account. [refused]: it will answer
 * the same next time, for instance to a secret that was changed. */
export class PaypalUnanswered extends Error {
  constructor(readonly what: "oauth" | "verify", readonly status: number) {
    super(`paypal ${what} ${status}`);
  }
  get refused(): boolean {
    return this.status >= 400 && this.status < 500 && this.status !== 408 && this.status !== 429;
  }
  /** Whether PayPal refused the account itself: its access is to be repaired,
   * and until then its messages cannot be read. */
  get accessRefused(): boolean {
    return this.what === "oauth" && this.refused;
  }
}

/** The end of one question to PayPal: its usual limit, or sooner when only
 * [left] milliseconds remain for all of them. */
const limit = (left: number): AbortSignal => AbortSignal.timeout(Math.max(1, Math.min(PROVIDER_CALL_TIMEOUT_MS, left)));

/** An access token of the account [cfg], asked for within [left] milliseconds. */
async function accessToken(cfg: PaypalConfig, fetchFn: typeof fetch, left: number): Promise<string> {
  const auth = btoa(`${cfg.client_id}:${cfg.secret}`);
  const res = await fetchFn(`${paypalApi(cfg.env)}/v1/oauth2/token`, {
    method: "POST",
    headers: {
      Authorization: `Basic ${auth}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: "grant_type=client_credentials",
    signal: limit(left),
  });
  if (!res.ok) throw new PaypalUnanswered("oauth", res.status);
  return (await res.json()).access_token;
}

/** Asks PayPal whether the message with [headers] and [event] was sent for the
 * webhook of [cfg], and answers its token with PayPal's word. Throws when PayPal
 * does not answer: an outage of the verifier is not a verification. [left] says
 * how many milliseconds remain, for a caller that asks several accounts. */
export async function verifyMessage(
  cfg: PaypalConfig,
  headers: Headers,
  event: Row,
  fetchFn: typeof fetch,
  left: () => number = () => PROVIDER_CALL_TIMEOUT_MS,
): Promise<{ token: string; status: unknown }> {
  const token = await accessToken(cfg, fetchFn, left());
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
      signal: limit(left()),
    },
  );
  if (!res.ok) throw new PaypalUnanswered("verify", res.status);
  return { token, status: (await res.json()).verification_status };
}
