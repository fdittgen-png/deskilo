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
// the message: that business asks PayPal for the capture's order. No business is
// asked for a message that lacks a part of its signature or names no capture.
// When PayPal does not name an order it is asked to deliver again (503). So it is
// while the access of the payment's business is missing, and when nobody verifies
// a message while the access of a business is missing or refused: it may be for
// that one.
//
// However a payment was found, it is the one the message is about only when it
// has the order and the capture the message and PayPal name. A message no business
// verifies, a refund of an order that is not ours and a dispute that names no
// capture of ours are acknowledged and left alone.
//
// Then the payment's refunds and disputes are read whole, whatever the event
// says, so a report that was missed heals with the next one. What PayPal refuses
// for good leaves what the event itself says; a passing failure is a 5xx.
import { chosenDateStop } from "../_shared/chosen_date.ts";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2.121.0";
import { captureIdOf, disputedCaptures, isDisputeEvent, processesEvents, REFUND_EVENTS, relatedOrderOf, reversalReason } from "./event_rules.ts";
import { carriesSignature, paypalConfig, PaypalUnanswered, verifyMessage } from "./account.ts";
import { lacksAccess, type PaypalConfig, withEnvironment } from "../_shared/paypal_access.ts";
import { AdjustmentsUnread, keepReport, type KeptPayment, readJson, readOver } from "../_shared/payment_adjustments.ts";
import { paypalDispute, paypalRefund, readPaypalAdjustments } from "../_shared/paypal_adjustments.ts";
import { tookLate } from "../_shared/late_payment.ts";
import { intentIdOf, provisionalIntent } from "../_shared/provisional_intent.ts";
import { paypalApi } from "../_shared/providers.ts";
import { describeError, logLine } from "../_shared/log.ts";
import { markMessages } from "../_shared/unread_messages.ts";

const FN = "paypal-webhook";

type Row = Record<string, unknown>;
type Known = KeptPayment & { workspace_id: string; capture_id: string | null };
type Account = { cfg: PaypalConfig; token: string };

export interface ReversalDeps {
  admin: SupabaseClient;
  env: (name: string) => string | undefined;
  fetch: typeof fetch;
  allowTest: boolean;
  /** The time now, in milliseconds. */
  now: () => number;
}

const COLUMNS = "id, provider, order_id, workspace_id, capture_id";

/** How long all accounts together may be asked whether a message is theirs: a
 * sender waits for the answer. What was not reached is asked next time. */
const ACCOUNTS_LIMIT_MS = 30_000;

/** The accounts could not all be asked in time, and none had verified yet. */
class AccountsNotAllAsked extends Error {}

/** Nobody verified the message, and an account that could not be asked for want
 * of a working access may be the one it is for. */
class AccessMissing extends Error {}

const respond = (body: string, status: number) => new Response(body, { status });

/** The payment whose [column] is [value]; a failed read throws. */
async function paymentBy(admin: SupabaseClient, column: string, value: string | null): Promise<Known | null> {
  if (!value) return null;
  const { data, error } = await admin
    .from("payment_intents")
    .select(COLUMNS)
    .eq("provider", "paypal")
    .eq(column, value)
    .maybeSingle<Known>();
  if (error) throw new Error("intent lookup failed");
  return data;
}

/** The payment a refund's [resource] is about, by its [capture], by its order or
 * as the attempt of ours that waits for its order. One that has another order
 * or another capture than the resource names is not it. */
async function refunded(admin: SupabaseClient, resource: Row, capture: string | null): Promise<Known | null> {
  const order = relatedOrderOf(resource);
  const about = (found: Known | null): Known | null => {
    if (!found) return null;
    const otherOrder = order && !found.order_id.startsWith("pending:") && found.order_id !== order;
    const otherCapture = capture && found.capture_id && found.capture_id !== capture;
    return otherOrder || otherCapture ? null : found;
  };
  const known = about(await paymentBy(admin, "capture_id", capture)) ?? about(await paymentBy(admin, "order_id", order));
  const named = intentIdOf(resource.custom_id);
  if (known || !named) return known;
  const waiting = await provisionalIntent<Known>(admin, ["paypal"], named, COLUMNS);
  if (waiting.error) throw new Error("intent lookup failed");
  // The attempt may have got its order between the reads: by the order once more.
  return about(waiting.data) ?? about(await paymentBy(admin, "order_id", order));
}

/** The first payment of ours a [dispute] is about. */
async function disputed(admin: SupabaseClient, dispute: Row): Promise<Known | null> {
  for (const capture of disputedCaptures(dispute)) {
    const payment = await paymentBy(admin, "capture_id", capture);
    if (payment) return payment;
  }
  return null;
}

/** Whether an account may be asked now: one of its [holders] stands in real time or holds a test access, or it is the
 * installation's own (null). */
async function mayAsk(holders: Array<string | null>, deps: ReversalDeps): Promise<boolean> {
  for (const id of holders) {
    if (!id || !await chosenDateStop(FN, deps.admin, id, "paypal")) return true;
  }
  return false;
}

/** The account whose own webhook verifies the message, each asked once; null
 * when none does. Throws when one could not be asked now and no other verifies.
 * Each delivery begins at another account, so that none stays out of reach. */
async function verifier(event: Row, headers: Headers, deps: ReversalDeps): Promise<Account | null> {
  const { data, error } = await deps.admin.from("payment_credentials").select("workspace_id, config").eq("provider", "paypal");
  if (error) throw new Error("credential lookup failed");
  const stored = (data ?? []) as Array<{ workspace_id: string; config: Record<string, string> | null }>;
  // each account once, with the businesses that hold it; the installation's own belongs to none
  const accounts = new Map<string, { cfg: PaypalConfig; holders: Array<string | null> }>();
  let missing = false;
  for (const one of [...stored, { workspace_id: null, config: {} }]) {
    const cfg = withEnvironment(one.config ?? {}, deps.env);
    if (lacksAccess(cfg)) {
      // the installation needs none of its own where businesses have theirs
      if (one.workspace_id || stored.length === 0) missing = true;
      continue;
    }
    const name = `${cfg.webhook_id} ${cfg.client_id}`;
    accounts.set(name, { cfg, holders: [...accounts.get(name)?.holders ?? [], one.workspace_id] });
  }
  const end = deps.now() + ACCOUNTS_LIMIT_MS;
  const left = () => end - deps.now();
  const all = [...accounts.values()];
  const first = all.length ? deps.now() % all.length : 0;
  let unasked: unknown = null;
  let rests = false;
  for (const { cfg, holders } of [...all.slice(first), ...all.slice(0, first)]) {
    if (left() <= 0) throw new AccountsNotAllAsked("accounts not all asked in time");
    if (!await mayAsk(holders, deps)) {
      rests = true;
      continue;
    }
    try {
      const { token, status } = await verifyMessage(cfg, headers, event, deps.fetch, left);
      if (status === "SUCCESS") return { cfg, token };
    } catch (e) {
      // An account whose question PayPal refuses verifies nothing; one that cannot be asked now, or whose access is refused, may.
      logLine("info", FN, "reversal_account_did_not_verify", { error: describeError(e) });
      if (e instanceof PaypalUnanswered && e.accessRefused) missing = true;
      else if (!(e instanceof PaypalUnanswered && e.refused)) unasked = e;
    }
  }
  if (unasked) throw left() <= 0 ? new AccountsNotAllAsked("accounts not all asked in time") : unasked;
  // one that rests may be the one the message is for: it comes again
  if (rests) throw new AccountsNotAllAsked("an account rests on a chosen date");
  if (missing) throw new AccessMissing("an account has no working access");
  return null;
}

/** The payment of a [capture] nobody here knows yet, as the [account] that
 * verified the message is told by PayPal. "again": PayPal does not name the
 * order, or our attempt does not know its order yet. */
async function placed(capture: string, account: Account, deps: ReversalDeps): Promise<Known | null | "again"> {
  let body: Row;
  try {
    body = await readJson(deps.fetch, `${paypalApi(account.cfg.env)}/v2/payments/captures/${encodeURIComponent(capture)}`, account.token);
  } catch (e) {
    if (e instanceof AdjustmentsUnread) return "again";
    throw e;
  }
  const payment = await refunded(deps.admin, body, capture);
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
  const named = dispute ? null : captureIdOf(resource);
  let payment: Known | null;
  let account: Account | null = null;
  try {
    payment = dispute ? await disputed(deps.admin, resource) : await refunded(deps.admin, resource, named);
    if (payment) {
      // With a chosen date a live access asks nobody, not even whether the message is genuine; PayPal sends it again.
      if (await chosenDateStop(FN, deps.admin, payment.workspace_id, "paypal")) return respond("chosen_date", 503);
      const cfg = await paypalConfig(deps.admin, payment.workspace_id, deps.env);
      if (lacksAccess(cfg)) {
        logLine("info", FN, "not_configured_for_workspace", { detail: payment.workspace_id });
        await markMessages(FN, deps.admin, payment.workspace_id, "paypal", true);
        return respond("not_configured", 503);
      }
      const { token, status } = await verifyMessage(cfg, headers, event, deps.fetch);
      if (status !== "SUCCESS") {
        logLine("error", FN, "verification_failed", { status });
        return respond("verification_failed", 400);
      }
      account = { cfg, token };
    } else if (!dispute && !relatedOrderOf(resource)) {
      if (!carriesSignature(headers, deps.now())) {
        logLine("info", FN, "reversal_without_signature_parts", { type });
        return respond("verification_failed", 400);
      }
      // Without a capture nobody could place it, whoever verified it.
      if (named) account = await verifier(event, headers, deps);
    }
  } catch (e) {
    logLine("error", FN, "reversal_not_verified_now", { error: describeError(e) });
    if (e instanceof AccountsNotAllAsked) return respond("not_ready", 503);
    if (e instanceof AccessMissing) return respond("not_configured", 503);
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
    const found = payment ?? (named ? await placed(named, account, deps) : null);
    if (found === "again" || found?.order_id.startsWith("pending:")) {
      logLine("info", FN, "reversal_not_placed_yet_retry", { type });
      return respond("not_ready", 503);
    }
    if (!found) {
      logLine("info", FN, "reversal_of_another_order_ignoring", { type });
      return respond("ok", 200);
    }
    // found over an account another business shares: its own stands on a chosen date all the same
    if (!payment && await chosenDateStop(FN, deps.admin, found.workspace_id, "paypal")) return respond("chosen_date", 503);
    const kind = dispute || type === "PAYMENT.CAPTURE.REVERSED" ? "chargeback" : "refund";
    if (await tookLate(deps.admin, FN, { provider: "paypal", number: found.order_id, kind })) return respond("ok", 200);
    const capture = found.capture_id ?? named;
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
