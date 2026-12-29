// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refunds and disputes of a PayPal payment: the refunds stand in its order,
// the disputes are listed by its capture and read one by one, because only the
// single dispute says how it ended.
//
// spec: developer.paypal.com "Orders v2" (`purchase_units[].payments.refunds`),
// "Refund", "Customer disputes" (`disputed_transaction_id` filter,
// `dispute_outcome.outcome_code`) -- field names as documented, not verified
// against a live account.
import { toMinor } from "./money.ts";
import { type Adjustment, AdjustmentsUnread, type Reading, isoTime, readJson, reasonWord } from "./payment_adjustments.ts";

type Row = Record<string, unknown>;

/** The amount of a PayPal object in minor units, with its currency. */
function money(value: unknown): { amountCents: number | null; currency: string | null } {
  const amount = (value ?? {}) as Row;
  const currency = String(amount.currency_code ?? "").toUpperCase();
  const cents = toMinor(amount.value as string | undefined, currency);
  return cents === null || cents < 0 ? { amountCents: null, currency: null } : { amountCents: cents, currency };
}

/** The states PayPal's refund words stand for; any other word says nothing. */
const REFUND_STATES: Record<string, "open" | "done" | "failed"> = {
  COMPLETED: "done",
  PENDING: "open",
  FAILED: "failed",
  CANCELLED: "failed",
};

/** A PayPal refund as a record. [told] is the state its event stands for and
 * holds where given; without it, a refund whose word says nothing is open. */
export function paypalRefund(refund: Row, told?: "open" | "done" | "failed", reason: string | null = null): Adjustment[] {
  if (typeof refund.id !== "string") return [];
  return [{
    kind: "refund",
    number: refund.id,
    state: told ?? REFUND_STATES[String(refund.status)] ?? "open",
    ...money(refund.amount),
    at: isoTime(refund.create_time),
    reason,
  }];
}

/** A PayPal dispute as a record. Only the outcome in the buyer's favour is
 * known as lost; every other end is kept as ended, for a person to say. */
export function paypalDispute(dispute: Row): Adjustment[] {
  if (typeof dispute.dispute_id !== "string") return [];
  const outcome = (dispute.dispute_outcome as Row | undefined)?.outcome_code;
  const state = dispute.status !== "RESOLVED" ? "open" : outcome === "RESOLVED_BUYER_FAVOUR" ? "lost" : "ended";
  return [{
    kind: "dispute",
    number: dispute.dispute_id,
    state,
    ...money(dispute.dispute_amount),
    at: isoTime(dispute.create_time),
    reason: reasonWord(dispute.reason),
  }];
}

/** The refunds the body of an [order] names, of every capture of it. */
export const refundsOfOrder = (order: Row): Adjustment[] =>
  ((order.purchase_units ?? []) as Row[])
    .flatMap((unit) => (((unit.payments as Row | undefined)?.refunds ?? []) as Row[]))
    .flatMap((refund) => paypalRefund(refund));

/** The disputes PayPal has of the capture [captureId]. An account that may not
 * read disputes has none to tell here: they come with their own events. The list
 * counts as whole only when it was read and names no further page. */
export async function readPaypalDisputes(fetchFn: typeof fetch, base: string, token: string, captureId: string): Promise<Reading> {
  try {
    const list = await readJson(
      fetchFn,
      `${base}/v1/customer/disputes?disputed_transaction_id=${encodeURIComponent(captureId)}`,
      token,
    );
    const numbers = ((list.items ?? []) as Row[]).map((d) => d.dispute_id).filter((id) => typeof id === "string") as string[];
    const whole = await Promise.all(
      numbers.map((id) => readJson(fetchFn, `${base}/v1/customer/disputes/${encodeURIComponent(id)}`, token)),
    );
    const more = ((list.links ?? []) as Row[]).some((link) => link.rel === "next");
    return { list: whole.flatMap(paypalDispute), complete: more ? [] : ["dispute"] };
  } catch (e) {
    if (e instanceof AdjustmentsUnread && e.refused) return { list: [], complete: [] };
    throw e;
  }
}

/** The refunds and disputes PayPal has of the payment with [orderId], and of
 * its capture where that is known. */
export async function readPaypalAdjustments(
  fetchFn: typeof fetch,
  base: string,
  token: string,
  orderId: string,
  captureId: string | null,
): Promise<Reading> {
  const [order, disputes] = await Promise.all([
    readJson(fetchFn, `${base}/v2/checkout/orders/${encodeURIComponent(orderId)}`, token),
    captureId ? readPaypalDisputes(fetchFn, base, token, captureId) : Promise.resolve<Reading>({ list: [], complete: [] }),
  ]);
  return { list: [...refundsOfOrder(order), ...disputes.list], complete: ["refund", ...disputes.complete] };
}
