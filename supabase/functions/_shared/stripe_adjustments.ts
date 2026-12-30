// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refunds and disputes of a Stripe payment, read from Stripe's own lists: a
// charge names only a running total and does not carry its refunds.
//
// spec: docs.stripe.com "Refund object", "Dispute object", "List all refunds",
// "List all disputes" (`payment_intent` filter) -- field names as documented,
// not verified against a live account.
import { type Adjustment, isoTime, pageOf, type Pages, readingOf, readJson, type Reading, reasonWord, together, unlessRefused } from "./payment_adjustments.ts";

type Row = Record<string, unknown>;

/** The most entries Stripe puts on one page of a list. */
const PAGE = 100;

/** The amount and currency of a Stripe object, already in minor units. */
function money(object: Row): { amountCents: number | null; currency: string | null } {
  const currency = String(object.currency ?? "").toUpperCase();
  const amount = object.amount;
  return Number.isSafeInteger(amount) && (amount as number) >= 0 && /^[A-Z]{3}$/.test(currency)
    ? { amountCents: amount as number, currency }
    : { amountCents: null, currency: null };
}

/** A Stripe refund as a record. */
export function stripeRefund(refund: Row): Adjustment[] {
  if (typeof refund.id !== "string") return [];
  const state = refund.status === "succeeded"
    ? "done"
    : refund.status === "failed" || refund.status === "canceled"
    ? "failed"
    : "open";
  return [{ kind: "refund", number: refund.id, state, ...money(refund), at: isoTime(refund.created), reason: reasonWord(refund.reason) }];
}

/** A Stripe dispute as a record, and each fee Stripe states for it as one of
 * its own. An inquiry that closed without a dispute and a dispute that was
 * prevented took no money for good: both are won. */
export function stripeDispute(dispute: Row): Adjustment[] {
  if (typeof dispute.id !== "string") return [];
  const state = ["won", "warning_closed", "prevented"].includes(String(dispute.status))
    ? "won"
    : dispute.status === "lost"
    ? "lost"
    : "open";
  const moves = (Array.isArray(dispute.balance_transactions) ? dispute.balance_transactions : []) as Row[];
  const fees = moves.filter((m) => m !== null && typeof m === "object" && typeof m.id === "string" && Number.isSafeInteger(m.fee));
  const sum = (sign: 1 | -1) => fees.reduce((all, m) => all + Math.max(0, sign * (m.fee as number)), 0);
  // A fee Stripe takes back again stands as a negative one on a later move.
  const givenBack = sum(1) > 0 && sum(-1) >= sum(1);
  return [
    { kind: "dispute", number: dispute.id, state, ...money(dispute), at: isoTime(dispute.created), reason: reasonWord(dispute.reason) },
    ...fees.filter((m) => (m.fee as number) > 0).map((m): Adjustment => ({
      kind: "fee",
      number: m.id as string,
      state: givenBack ? "failed" : "done",
      ...money({ amount: m.fee, currency: m.currency }),
      at: isoTime(m.created),
      reason: "dispute",
    })),
  ];
}

/** Every entry of the Stripe list at [path] for [paymentIntent]. */
async function listOf(fetchFn: typeof fetch, base: string, key: string, path: string, paymentIntent: string): Promise<Pages> {
  const all: Row[] = [];
  let after = "";
  while (true) {
    const page = await readJson(
      fetchFn,
      `${base}/v1/${path}?payment_intent=${encodeURIComponent(paymentIntent)}&limit=${PAGE}` +
        (after ? `&starting_after=${encodeURIComponent(after)}` : ""),
      key,
    );
    const rows = pageOf(page.data);
    all.push(...(rows ?? []));
    const last = rows?.at(-1)?.id;
    // More entries without a last one to go on from: the list is cut off.
    if (rows === null || page.has_more !== true || typeof last !== "string") return { rows: all, whole: rows !== null && page.has_more !== true };
    after = last;
  }
}

/** The refunds and disputes Stripe has of [paymentIntent], read with [key]. */
export async function readStripeAdjustments(
  fetchFn: typeof fetch,
  base: string,
  key: string,
  paymentIntent: string,
): Promise<Reading> {
  const [refunds, disputes] = await Promise.all([
    unlessRefused(listOf(fetchFn, base, key, "refunds", paymentIntent)),
    unlessRefused(listOf(fetchFn, base, key, "disputes", paymentIntent)),
  ]);
  return together(readingOf("refund", refunds, stripeRefund), readingOf("dispute", disputes, stripeDispute));
}

/** Where Stripe is reached; an installation's test may name another place. */
export const stripeApi = (env: (name: string) => string | undefined): string =>
  env("STRIPE_API_BASE") ?? "https://api.stripe.com";
