// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refunds and chargebacks of a Mollie payment, read from the payment's own
// two lists. Mollie reports only the payment's number, so every report reads
// both.
//
// spec: docs.mollie.com "List payment refunds", "List payment chargebacks" --
// field names as documented, not verified against a live account. A chargeback
// has no state and no fee there: only `reversedAt` says that it was reversed.
import { toMinor } from "./money.ts";
import { type Adjustment, isoTime, pageOf, type Pages, readingOf, readJson, type Reading, reasonWord, together, unlessRefused } from "./payment_adjustments.ts";
import { mollieApi } from "./providers.ts";

type Row = Record<string, unknown>;

/** The amount of a Mollie object in minor units, with its currency. */
function money(value: unknown): { amountCents: number | null; currency: string | null } {
  const amount = (value ?? {}) as Row;
  const currency = String(amount.currency ?? "").toUpperCase();
  const cents = toMinor(amount.value as string | undefined, currency);
  return cents === null || cents < 0 ? { amountCents: null, currency: null } : { amountCents: cents, currency };
}

/** A Mollie refund as a record. */
export function mollieRefund(refund: Row): Adjustment[] {
  if (typeof refund.id !== "string") return [];
  const state = refund.status === "refunded"
    ? "done"
    : refund.status === "failed" || refund.status === "canceled"
    ? "failed"
    : "open";
  return [{ kind: "refund", number: refund.id, state, ...money(refund.amount), at: isoTime(refund.createdAt), reason: null }];
}

/** A Mollie chargeback as a record: won once it was reversed. Until then it is
 * open, because Mollie never says that one is lost. */
export function mollieChargeback(chargeback: Row): Adjustment[] {
  if (typeof chargeback.id !== "string") return [];
  return [{
    kind: "dispute",
    number: chargeback.id,
    state: isoTime(chargeback.reversedAt) ? "won" : "open",
    ...money(chargeback.amount),
    at: isoTime(chargeback.createdAt),
    reason: reasonWord((chargeback.reason as Row | null | undefined)?.code),
  }];
}

/** Every entry of the list [name] of the payment. */
async function listOf(fetchFn: typeof fetch, key: string, paymentId: string, name: "refunds" | "chargebacks"): Promise<Pages> {
  const all: Row[] = [];
  let whole = true;
  let url: string | null = `${mollieApi()}/v2/payments/${encodeURIComponent(paymentId)}/${name}?limit=250`;
  while (url) {
    const page: Row = await readJson(fetchFn, url, key);
    const rows = pageOf((page._embedded as Row | undefined)?.[name]);
    all.push(...(rows ?? []));
    const next = (page._links as Row | undefined)?.next as Row | null | undefined;
    // The key goes only to Mollie itself, whatever address an answer names; a
    // next page that is not read there leaves the list cut off.
    url = typeof next?.href === "string" && next.href.startsWith(`${mollieApi()}/`) ? next.href : null;
    whole &&= rows !== null && (!next || url !== null);
  }
  return { rows: all, whole };
}

/** The refunds and chargebacks Mollie has of [paymentId], read with [key]. */
export async function readMollieAdjustments(fetchFn: typeof fetch, key: string, paymentId: string): Promise<Reading> {
  const [refunds, chargebacks] = await Promise.all([
    unlessRefused(listOf(fetchFn, key, paymentId, "refunds")),
    unlessRefused(listOf(fetchFn, key, paymentId, "chargebacks")),
  ]);
  return together(readingOf("refund", refunds, mollieRefund), readingOf("dispute", chargebacks, mollieChargeback));
}
