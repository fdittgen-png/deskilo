// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refund or a dispute at PayPal is kept on its online payment, each by
// PayPal's own number (payment_adjustment_put_v1). Nothing is booked; a person
// corrects the ledger.
//
// A refund names its capture by its `up` link, sometimes the order, sometimes
// our attempt; a dispute names the seller's numbers of its payments. A payment
// we know is verified with its own business's account. A refund whose payment
// nobody here knows yet is placed by the business whose own webhook verifies
// the message: that business asks PayPal for the capture's order. When PayPal
// does not name one it is asked to deliver again (503). A message no business
// verifies, a refund of an order that is not ours and a dispute that names no
// capture of ours are acknowledged and left alone.
//
// Then the payment's refunds and disputes are read whole, whatever the event
// says, so a report that was missed heals with the next one. What PayPal refuses
// for good leaves what the event itself says; a passing failure is a 5xx.
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { captureIdOf, disputedCaptures, isDisputeEvent, processesEvents, REFUND_EVENTS, relatedOrderOf, reversalReason } from "./event_rules.ts";
import { type PaypalConfig, paypalConfig, PaypalUnanswered, verifyMessage, withEnvironment } from "./account.ts";
import { AdjustmentsUnread, keepReport, type KeptPayment, readJson, readOver } from "../_shared/payment_adjustments.ts";
import { paypalDispute, paypalRefund, readPaypalAdjustments } from "../_shared/paypal_adjustments.ts";
import { tookLate } from "../_shared/late_payment.ts";
import { intentIdOf } from "../_shared/provisional_intent.ts";
import { paypalApi } from "../_shared/providers.ts";
import { describeError, logLine } from "../_shared/log.ts";

const FN = "paypal-webhook";

type Row = Record<string, unknown>;
type Known = KeptPayment & { workspace_id: string; capture_id: string | null };
type Account = { cfg: PaypalConfig; token: string };

export interface ReversalDeps {
  admin: SupabaseClient;
  env: (name: string) => string | undefined;
  fetch: typeof fetch;
  allowTest: boolean;
}

const respond = (body: string, status: number) => new Response(body, { status });

/** The payment whose [column] is [value]; a failed read throws. */
async function paymentBy(admin: SupabaseClient, column: string, value: string | null): Promise<Known | null> {
  if (!value) return null;
  const { data, error } = await admin
    .from("payment_intents")
    .select("id, provider, order_id, workspace_id, capture_id")
    .eq("provider", "paypal")
    .eq(column, value)
    .maybeSingle<Known>();
  if (error) throw new Error("intent lookup failed");
  return data;
}

/** The payment the resource of a refund names: by its capture, by its order or
 * as our own attempt. */
const refunded = async (admin: SupabaseClient, resource: Row): Promise<Known | null> =>
  await paymentBy(admin, "capture_id", captureIdOf(resource)) ??
    await paymentBy(admin, "order_id", relatedOrderOf(resource)) ??
    await paymentBy(admin, "id", intentIdOf(resource.custom_id));

/** The first payment of ours a [dispute] is about. */
async function disputed(admin: SupabaseClient, dispute: Row): Promise<Known | null> {
  for (const capture of disputedCaptures(dispute)) {
    const payment = await paymentBy(admin, "capture_id", capture);
    if (payment) return payment;
  }
  return null;
}

/** The account whose own webhook verifies the message, each asked once; null
 * when none does. Throws when one could not be asked now and no other verifies. */
async function verifier(event: Row, headers: Headers, deps: ReversalDeps): Promise<Account | null> {
  const { data, error } = await deps.admin.from("payment_credentials").select("workspace_id, config").eq("provider", "paypal");
  if (error) throw new Error("credential lookup failed");
  const stored = ((data ?? []) as Array<{ config: Record<string, string> | null }>).map((row) => row.config ?? {});
  const accounts = new Map([...stored, {}].map((one) => withEnvironment(one, deps.env))
    .filter((cfg) => cfg.webhook_id && cfg.client_id).map((cfg) => [`${cfg.webhook_id} ${cfg.client_id}`, cfg]));
  let unasked: unknown = null;
  for (const cfg of accounts.values()) {
    try {
      const { token, status } = await verifyMessage(cfg, headers, event, deps.fetch);
      if (status === "SUCCESS") return { cfg, token };
    } catch (e) {
      // An account PayPal refuses verifies nothing; one that cannot be asked now may.
      if (!(e instanceof PaypalUnanswered && e.refused)) unasked = e;
    }
  }
  if (unasked) throw unasked;
  return null;
}

/** The payment of a capture nobody here knows yet, as the [account] that
 * verified the message is told by PayPal. "again": PayPal does not name the
 * order, or our attempt does not know its order yet. */
async function placed(resource: Row, account: Account, deps: ReversalDeps): Promise<Known | null | "again"> {
  const capture = captureIdOf(resource);
  if (!capture) return "again";
  let body: Row;
  try {
    body = await readJson(deps.fetch, `${paypalApi(account.cfg.env)}/v2/payments/captures/${encodeURIComponent(capture)}`, account.token);
  } catch (e) {
    if (e instanceof AdjustmentsUnread) return "again";
    throw e;
  }
  const payment = await refunded(deps.admin, { ...body, links: [] });
  if (!payment) return relatedOrderOf(body) ? null : "again";
  // The attempt must be of a business that uses this very account.
  const own = await paypalConfig(deps.admin, payment.workspace_id, deps.env);
  return own.webhook_id === account.cfg.webhook_id && own.client_id === account.cfg.client_id ? payment : null;
}

/** Keeps the refunds and disputes of the payment [event] is about. Answers like
 * the rest of the webhook: 2xx handled or not ours, 5xx deliver again. */
export async function handleReversal(event: Row, headers: Headers, deps: ReversalDeps): Promise<Response> {
  const type = String(event.event_type);
  const resource = (event.resource ?? {}) as Row;
  const dispute = isDisputeEvent(type);
  let payment: Known | null;
  let account: Account | null = null;
  try {
    payment = dispute ? await disputed(deps.admin, resource) : await refunded(deps.admin, resource);
    if (payment) {
      const cfg = await paypalConfig(deps.admin, payment.workspace_id, deps.env);
      if (!cfg.webhook_id || !cfg.client_id) {
        logLine("info", FN, "not_configured_for_workspace", { detail: payment.workspace_id });
        return respond("not_configured", 200);
      }
      const { token, status } = await verifyMessage(cfg, headers, event, deps.fetch);
      if (status !== "SUCCESS") {
        logLine("error", FN, "verification_failed", { status });
        return respond("verification_failed", 400);
      }
      account = { cfg, token };
    } else if (!dispute && !relatedOrderOf(resource)) {
      account = await verifier(event, headers, deps);
    }
  } catch (e) {
    logLine("error", FN, "reversal_not_verified_now", { error: describeError(e) });
    return respond("verification_error", 500);
  }
  if (!account) {
    logLine("info", FN, "reversal_of_no_payment_of_ours_ignoring", { type });
    return respond("ok", 200);
  }
  if (!processesEvents(account.cfg, deps.allowTest)) {
    logLine("info", FN, "test_event_ignored");
    return respond("ok", 200);
  }
  try {
    const found = payment ?? await placed(resource, account, deps);
    if (found === "again" || found?.order_id.startsWith("pending:")) {
      logLine("info", FN, "reversal_not_placed_yet_retry", { type });
      return respond("not_ready", 503);
    }
    if (!found) {
      logLine("info", FN, "reversal_of_another_order_ignoring", { type });
      return respond("ok", 200);
    }
    const kind = dispute || type === "PAYMENT.CAPTURE.REVERSED" ? "chargeback" : "refund";
    if (await tookLate(deps.admin, FN, { provider: "paypal", number: found.order_id, kind })) return respond("ok", 200);
    const capture = found.capture_id ?? captureIdOf(resource);
    const reading = await readPaypalAdjustments(deps.fetch, paypalApi(account.cfg.env), account.token, found.order_id, capture);
    // A reversal is PayPal's own taking back, not a refund the business made: its word says so.
    const word = type === "PAYMENT.CAPTURE.REVERSED" ? type : null;
    const told = dispute ? paypalDispute(resource) : paypalRefund(resource, REFUND_EVENTS[type], word);
    const sums = !dispute && REFUND_EVENTS[type] === "done" ? [{ kind: "refund" as const, reason: reversalReason(type, resource) }] : [];
    const kept = await keepReport(deps.admin, FN, found, readOver(told, reading), sums);
    return kept ? respond("ok", 200) : respond("reversal_record_failed", 500);
  } catch (e) {
    logLine("error", FN, "reversal_read_failed", { error: describeError(e) });
    return respond("reversal_read_failed", 500);
  }
}
