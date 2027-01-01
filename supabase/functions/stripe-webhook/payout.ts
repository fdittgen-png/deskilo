// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 -- a Stripe payout reaches the books: `payout.paid` / `.failed` /
// `.canceled` records the payout and links the payments its balance
// transactions carry (`record_provider_payout_v1`, 0687), so the posting engine
// can move the clearing account to the bank (0698).
//
// A payout event names no checkout session, so the workspace is the one whose
// OWN webhook secret signed it (the same per-workspace secrets as a payment's
// event, tried in turn; an event only the installation's secret signs belongs
// to no workspace and is acknowledged unread). While a signing secret or the key
// is missing the payout cannot be read, and Stripe sends it again; a secret and a
// key count together, both stored by the workspace. Its balance
// transactions are read with that workspace's key; their ids are the
// `provider_transaction_id` recorded with each payment's fee.
//
// spec: docs.stripe.com "Payout object" (`amount`, `currency`, `arrival_date`,
// `status`) and "List all balance transactions" (`payout`, `type`,
// `has_more`/`starting_after`) -- field names as documented, not verified
// against a live account.
import { chosenDateStop } from "../_shared/chosen_date.ts";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2.121.0";
import { installationAccess, ownAccess, secretMissing } from "../_shared/stripe_access.ts";
import { tookLate } from "../_shared/late_payment.ts";
import { describeError, logLine } from "../_shared/log.ts";
import { markMessages } from "../_shared/unread_messages.ts";

const FN = "stripe-webhook";

/** The payout statuses the books record, by event type. */
const STATUS: Record<string, string> = {
  "payout.paid": "paid",
  "payout.failed": "failed",
  "payout.canceled": "canceled",
};

/** The most pages of a payout's balance transactions read: a payout of more
 * than 100 x this many payments is not recorded in one event. */
export const MAX_PAYOUT_PAGES = 20; // not-mirrored: a run's own page budget against the provider

export interface PayoutDeps {
  admin: () => SupabaseClient;
  env: (name: string) => string | undefined;
  fetch: typeof fetch;
}

type Row = Record<string, unknown>;

/** Whether [type] is a payout event the books record. */
export const isPayoutEvent = (type: unknown): boolean =>
  typeof type === "string" && type in STATUS;

/** The day (UTC) of a Stripe epoch-seconds timestamp, or null. */
function dayOf(epochSeconds: unknown): string | null {
  return typeof epochSeconds === "number" && Number.isFinite(epochSeconds)
    ? new Date(epochSeconds * 1000).toISOString().slice(0, 10)
    : null;
}

/** The ids of every balance transaction the payout carried. A key that may not
 * read them (4xx but 401 and 429) is permanent: null, the payout stays
 * unrecorded. Throws on a transient failure, and on a key Stripe does not know
 * (401), which is to be replaced, so Stripe redelivers. */
async function carriedTransactions(
  deps: PayoutDeps,
  key: string,
  payoutId: string,
): Promise<string[] | null> {
  const ids: string[] = [];
  let after = "";
  for (let page = 0; page < MAX_PAYOUT_PAGES; page++) {
    const url = `https://api.stripe.com/v1/balance_transactions?payout=${encodeURIComponent(payoutId)}&limit=100` +
      (after ? `&starting_after=${encodeURIComponent(after)}` : "");
    const res = await deps.fetch(url, { headers: { Authorization: `Bearer ${key}` } });
    if (res.status >= 400 && res.status < 500 && res.status !== 401 && res.status !== 429) {
      logLine("error", FN, "payout_read_refused", { status: res.status });
      return null;
    }
    if (!res.ok) throw new Error(`stripe payout read ${res.status}`);
    const body = (await res.json()) as Row;
    const data = (body.data ?? []) as Row[];
    for (const t of data) {
      if (typeof t.id === "string" && t.type !== "payout") ids.push(t.id);
    }
    if (body.has_more !== true || data.length === 0) return ids;
    after = String(data[data.length - 1].id);
  }
  throw new Error("stripe payout has more payments than one event reads");
}

/** Records the payout of [event]. [verify] says whether a secret signed the
 * event. Answers like the rest of the webhook: 2xx handled or not ours, 5xx
 * retry. */
export async function handlePayout(
  event: Row,
  verify: (secret: string) => Promise<boolean>,
  deps: PayoutDeps,
): Promise<Response> {
  const admin = deps.admin();
  const { data, error } = await admin
    .from("payment_credentials")
    .select("workspace_id, config")
    .eq("provider", "stripe");
  if (error) {
    logLine("error", FN, "payout_credential_lookup_failed");
    return new Response("not_ready", { status: 500 });
  }
  // EVERY workspace whose own secret signed the event: two spaces sharing one
  // Stripe account (a dev/test twin, one company's spaces) share its secret, and
  // a payout cannot be attributed to either of them by the signature alone.
  const signed: Array<{ workspaceId: string; key: string }> = [];
  const businesses = (data ?? []) as Array<{ workspace_id: string; config: Row | null }>;
  for (const row of businesses) {
    const { secret, key } = ownAccess(row.config);
    if (secret && (await verify(secret))) signed.push({ workspaceId: row.workspace_id, key });
  }
  if (signed.length > 1) {
    logLine("error", FN, "payout_signed_by_several", { workspaces: signed.length });
    return new Response("ok", { status: 200 });
  }
  const workspaceId = signed[0]?.workspaceId ?? "";
  const key = signed[0]?.key ?? "";
  if (!workspaceId) {
    const installation = installationAccess(deps.env).secret;
    if (secretMissing(businesses, deps.env) && !(installation && (await verify(installation)))) {
      logLine("info", FN, "payout_no_signing_secret_for_a_workspace");
      return new Response("not_configured", { status: 503 });
    }
    // Not signed by any workspace's own secret: another account's event, or
    // the installation's secret, which names no workspace. Never an error for
    // Stripe to retry; nothing is recorded.
    logLine("info", FN, "payout_no_workspace_signed_it_ignoring");
    return new Response("ok", { status: 200 });
  }
  const payout = ((event.data as Row | undefined)?.object ?? {}) as Row;
  const payoutId = typeof payout.id === "string" ? payout.id : "";
  const status = STATUS[String(event.type)];
  const amount = payout.amount;
  const currency = String(payout.currency ?? "").toUpperCase();
  if (!payoutId || !Number.isSafeInteger(amount) || !currency) {
    logLine("error", FN, "payout_malformed_payout_ignoring");
    return new Response("ok", { status: 200 });
  }
  // With a chosen date a live key asks nobody and nothing is recorded; Stripe sends the payout again.
  if (await chosenDateStop(FN, admin, workspaceId, "stripe")) return new Response("chosen_date", { status: 503 });
  if (await tookLate(admin, FN, { provider: "stripe", number: payoutId, kind: "payout", workspace: workspaceId })) {
    return new Response("ok", { status: 200 });
  }
  if (!key) {
    logLine("info", FN, "payout_no_api_key_for_the_workspace");
    await markMessages(FN, admin, workspaceId, "stripe", true);
    return new Response("not_configured", { status: 503 });
  }
  let transactions: string[] | null = [];
  try {
    // A failed or canceled payout carried nothing to the bank: no list needed.
    if (status === "paid") transactions = await carriedTransactions(deps, key, payoutId);
  } catch (e) {
    logLine("error", FN, "payout_read_failed", { error: describeError(e) });
    return new Response("payout_read_failed", { status: 500 });
  }
  if (transactions === null) return new Response("ok", { status: 200 });
  const recorded = await admin.rpc("record_provider_payout_v1", {
    p_workspace_id: workspaceId,
    p_provider: "stripe",
    p_payout_id: payoutId,
    p_amount_cents: amount,
    p_currency: currency,
    p_arrival_date: dayOf(payout.arrival_date),
    p_status: status,
    p_transaction_ids: transactions,
  });
  if (recorded.error) {
    logLine("error", FN, "payout_record_failed", { error: describeError(recorded.error) });
    return new Response("payout_record_failed", { status: 500 });
  }
  const answer = (recorded.data ?? {}) as Row;
  if (answer.reconciled === false) {
    // The nets of the payments linked do not add up to the payout: said, never
    // adjusted (the books keep both sides as they are).
    logLine("warn", FN, "payout_unreconciled", { payout: payoutId,
      net: answer.net_cents,
      amount });
  }
  return new Response("ok", { status: 200 });
}
