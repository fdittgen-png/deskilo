// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refund or a dispute at Stripe is kept on its online payment, each by
// Stripe's own number (payment_adjustment_put_v1): the payment is reversed
// while one of them took or holds money and stands again when none does.
// Nothing is booked; a person corrects the ledger.
//
// The event names a payment intent, not the checkout session, so the session is
// found with the key of a workspace whose OWN webhook secret signed the event
// (as for a payout, payout.ts). Every such workspace is tried in turn (two may
// share one Stripe account), then the installation's own secret and key.
//
// With the same key the payment's refunds and disputes are read whole, whatever
// the event says: a charge names only a running total, a webhook set up earlier
// sends perhaps only two of the events, and a report that was missed heals with
// the next one. A list Stripe refuses for good leaves what the event itself
// says; a passing failure asks Stripe to deliver again (5xx). A refund may come
// before its payment: it is kept at once, and the settlement finds it.
// Only "no such session" is acknowledged and recorded as nothing. A test-mode
// event records nothing.
//
// While a signing secret or a key is missing, or the key does not find a payment
// we know, the event cannot be read and Stripe sends it again. One that nobody's
// secret signed is not ours only when every business has its secret.
//
// spec: docs.stripe.com "Types of events" (`refund.*`, `charge.refunded`,
// `charge.dispute.*`), "Refund object", "Dispute object", "Charge object"
// (`amount_refunded`, `currency`, `payment_intent`), "List all Checkout
// Sessions" (`payment_intent` filter) -- field names as documented, not
// verified against a live account.
import { chosenDateStop } from "../_shared/chosen_date.ts";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { accessOf, secretMissing } from "./access.ts";
import { toMajor } from "../_shared/money.ts";
import { allowsTestPayments } from "../_shared/test_payments.ts";
import { tookLate } from "../_shared/late_payment.ts";
import { INTENT_KEY, intentIdOf, provisionalIntent } from "../_shared/provisional_intent.ts";
import { PROVIDER_CALL_TIMEOUT_MS } from "../_shared/limits.ts";
import { type Adjustment, keepReport, type KeptPayment, pageOf, readOver } from "../_shared/payment_adjustments.ts";
import { readStripeAdjustments, stripeApi, stripeDispute, stripeRefund } from "../_shared/stripe_adjustments.ts";
import { describeError, logLine } from "../_shared/log.ts";

const FN = "stripe-webhook";

/** The events of a refund or a dispute, with what their object is. */
const REVERSALS: Record<string, "refund" | "charge" | "dispute"> = {
  "refund.created": "refund",
  "refund.updated": "refund",
  "refund.failed": "refund",
  "charge.refunded": "charge",
  "charge.dispute.created": "dispute",
  "charge.dispute.updated": "dispute",
  "charge.dispute.closed": "dispute",
  "charge.dispute.funds_withdrawn": "dispute",
  "charge.dispute.funds_reinstated": "dispute",
};

export interface ReversalDeps {
  admin: () => SupabaseClient;
  env: (name: string) => string | undefined;
  fetch: typeof fetch;
}

type Row = Record<string, unknown>;

/** #3905 -- whether [event] is a test-mode event this installation ignores:
 * it takes no test payments ([env]'s operator switch). */
export const ignoresTestEvent = (event: Row, env: (name: string) => string | undefined): boolean =>
  event.livemode === false && !allowsTestPayments(env);

/** Whether [type] is an event of a refund or a dispute. */
export const isReversalEvent = (type: unknown): boolean =>
  typeof type === "string" && Object.hasOwn(REVERSALS, type);

/** Why a refunded [charge] reverses its payment, with the sum it names. */
function refundedReason(charge: Row): string {
  const type = "charge.refunded";
  const currency = String(charge.currency ?? "").toUpperCase();
  const minor = charge.amount_refunded;
  if (!currency || typeof minor !== "number" || !Number.isSafeInteger(minor)) return type;
  try {
    return `${type} ${toMajor(minor, currency)} ${currency}`;
  } catch {
    return `${type} ${minor} ${currency}`;
  }
}

/** The refunds or the dispute the event's [object] itself carries. A charge
 * carries its refunds only for an account on an older version of Stripe. */
function carried(kind: "refund" | "charge" | "dispute", object: Row): Adjustment[] {
  if (kind === "refund") return stripeRefund(object);
  if (kind === "dispute") return stripeDispute(object);
  return (pageOf((object.refunds as Row | null | undefined)?.data) ?? []).flatMap(stripeRefund);
}

/** A checkout session, and the attempt of ours it names, if it names one. */
type Session = { id: string; intent: string | null };

/** A key Stripe refused: permanent for this key, never "no such session". */
class KeyRefused extends Error {}

/** The checkout session of [paymentIntent], read with [key]; null when Stripe
 * has none. Throws [KeyRefused] on a refused key and an Error on a transient
 * failure. */
async function sessionOf(deps: ReversalDeps, key: string, paymentIntent: string): Promise<Session | null> {
  const res = await deps.fetch(
    `${stripeApi(deps.env)}/v1/checkout/sessions?payment_intent=${encodeURIComponent(paymentIntent)}&limit=1`,
    { headers: { Authorization: `Bearer ${key}` }, signal: AbortSignal.timeout(PROVIDER_CALL_TIMEOUT_MS) },
  );
  if (res.status === 404) return null;
  if (res.status === 401 || res.status === 403) throw new KeyRefused(`stripe session read ${res.status}`);
  if (!res.ok) throw new Error(`stripe session read ${res.status}`);
  const body = (await res.json()) as Row;
  const first = ((body.data ?? []) as Row[])[0];
  return typeof first?.id === "string"
    ? { id: first.id, intent: intentIdOf((first.metadata as Row | null | undefined)?.[INTENT_KEY]) }
    : null;
}

/** What an [event] is answered that no secret signed. Of a payment we know, it is
 * refused, or comes again while its own business of [businesses] lacks an
 * access; of any other, it is not ours unless a signing secret is missing. */
function unsigned(known: { workspace_id: string } | null, businesses: Array<{ workspace_id: string; config: Row | null }>, env: ReversalDeps["env"]): Response {
  const access = known && accessOf(businesses.find((b) => b.workspace_id === known.workspace_id)?.config ?? null, env);
  if (access ? !access.secret || !access.key : secretMissing(businesses, env)) {
    logLine("info", FN, "reversal_not_configured_for_a_workspace");
    return new Response("not_configured", { status: 503 });
  }
  logLine(known ? "error" : "info", FN, known ? "signature_verification_failed" : "reversal_no_workspace_signed_it_ignoring");
  return known ? new Response("verification_failed", { status: 400 }) : new Response("ok", { status: 200 });
}

/** Keeps the refunds and disputes of the payment [event] names. [verify] says whether a secret signed the
 * event. Answers like the rest of the webhook: 2xx handled or not ours, 5xx
 * retry. */
export async function handleReversal(
  event: Row,
  verify: (secret: string) => Promise<boolean>,
  deps: ReversalDeps,
): Promise<Response> {
  const admin = deps.admin();
  const { data, error } = await admin
    .from("payment_credentials")
    .select("workspace_id, config")
    .eq("provider", "stripe");
  if (error) {
    logLine("error", FN, "reversal_credential_lookup_failed");
    return new Response("not_ready", { status: 500 });
  }
  // Every key whose secret signed the event, the installation's own last.
  const signed: Array<{ workspaceId: string | null; key: string }> = [];
  const businesses = (data ?? []) as Array<{ workspace_id: string; config: Row | null }>;
  const candidates = [
    ...businesses.map((row) => ({ workspaceId: row.workspace_id as string | null, ...accessOf(row.config, deps.env) })),
    { workspaceId: null, ...accessOf(null, deps.env) },
  ];
  let withoutKey = false;
  for (const { workspaceId, secret, key } of candidates) {
    if (!secret || !(await verify(secret))) continue;
    if (key) signed.push({ workspaceId, key });
    else withoutKey = true;
  }
  if (ignoresTestEvent(event, deps.env)) {
    logLine("info", FN, "reversal_test_event_ignored");
    return new Response("ok", { status: 200 });
  }
  const object = ((event.data as Row | undefined)?.object ?? {}) as Row;
  const paymentIntent = typeof object.payment_intent === "string" ? object.payment_intent : "";
  if (!paymentIntent) {
    logLine("info", FN, "reversal_no_payment_intent_ignoring");
    return new Response("ok", { status: 200 });
  }
  if (signed.length === 0 && withoutKey) {
    logLine("info", FN, "reversal_no_api_key_for_a_workspace");
    return new Response("not_configured", { status: 503 });
  }
  const byColumn = (column: string, value: string) =>
    admin.from("payment_intents").select("id, provider, order_id, workspace_id").eq("provider", "stripe").eq(column, value)
      .maybeSingle<KeptPayment & { workspace_id: string }>();
  if (signed.length === 0) {
    const known = await byColumn("capture_id", paymentIntent);
    if (!known.error) return unsigned(known.data, businesses, deps.env);
    logLine("error", FN, "reversal_intent_lookup_failed");
    return new Response("not_ready", { status: 500 });
  }
  // A key only businesses with a chosen date hold asks nobody. Another business may share it and stand in real time.
  const keys: string[] = [];
  let rests = false;
  for (const { workspaceId, key } of signed) {
    if (keys.includes(key)) continue;
    if (workspaceId && await chosenDateStop(FN, admin, workspaceId, "stripe")) rests = true;
    else keys.push(key);
  }
  let session: Session | null = null;
  let sessionKey = "";
  let unread = false;
  for (const key of keys) {
    try {
      session = await sessionOf(deps, key, paymentIntent);
    } catch (e) {
      logLine("error", FN, "reversal_session_read_failed", { error: describeError(e) });
      unread = true;
      continue;
    }
    if (session) {
      sessionKey = key;
      break;
    }
  }
  if (!session) {
    if (unread) return new Response("session_read_failed", { status: 500 });
    // it may be a payment of the business that was not asked for: Stripe sends it again
    if (rests) return new Response("chosen_date", { status: 503 });
    // A payment recorded here has a session: a key that does not find it is of another account of Stripe.
    // And a business that signed the event but has no key could not be asked.
    const known = await byColumn("capture_id", paymentIntent);
    if (known.error || known.data || withoutKey) {
      logLine("error", FN, known.error ? "reversal_intent_lookup_failed" : "reversal_key_missing_or_of_another_account");
      return known.error ? new Response("not_ready", { status: 500 }) : new Response("not_configured", { status: 503 });
    }
    logLine("info", FN, "reversal_no_session_of_ours_ignoring");
    return new Response("ok", { status: 200 });
  }
  const carries = REVERSALS[String(event.type)];
  const kind = carries === "dispute" ? "chargeback" : "refund";
  if (await tookLate(admin, FN, { provider: "stripe", number: session.id, kind })) return new Response("ok", { status: 200 });
  let found = await byColumn("order_id", session.id);
  // An attempt whose order request got no certain answer does not know its
  // session yet: the payment's own notice places it, and this one comes again.
  // One that knows its session is not this session's.
  const waiting = !found.error && !found.data ? await provisionalIntent<{ id: string }>(admin, ["stripe"], session.intent, "id") : null;
  // It may have got its session between the two reads: by the session once more.
  if (waiting && !waiting.error && !waiting.data && session.intent) found = await byColumn("order_id", session.id);
  if (found.error || waiting?.error) {
    logLine("error", FN, "reversal_intent_lookup_failed");
    return new Response("not_ready", { status: 500 });
  }
  const payment = found.data;
  if (!payment) {
    logLine("info", FN, waiting?.data ? "reversal_session_not_placed_yet_retry" : "reversal_unknown_session_ignoring", { session: session.id });
    return waiting?.data ? new Response("not_ready", { status: 503 }) : new Response("ok", { status: 200 });
  }
  // found over the key of another business: its own stands on a chosen date all the same
  if (await chosenDateStop(FN, admin, payment.workspace_id, "stripe")) return new Response("chosen_date", { status: 503 });
  let reading;
  try {
    reading = await readStripeAdjustments(deps.fetch, stripeApi(deps.env), sessionKey, paymentIntent);
  } catch (e) {
    logLine("error", FN, "reversal_lists_read_failed", { error: describeError(e) });
    return new Response("lists_read_failed", { status: 500 });
  }
  const sums = carries === "charge" ? [{ kind: "refund" as const, reason: refundedReason(object) }] : [];
  if (!(await keepReport(admin, FN, payment, readOver(carried(carries, object), reading), sums))) {
    return new Response("reversal_record_failed", { status: 500 });
  }
  return new Response("ok", { status: 200 });
}
