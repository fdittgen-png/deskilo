// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The refunds, disputes and dispute fees of an online payment, as every payment
// provider's reader hands them over and as the database keeps them
// (payment_adjustment_put_v1). A running total is never added up: each one is
// known by the provider's own number, so a report that comes twice, late or in
// another order changes the state of its record and nothing else.
import { describeError, logLine } from "./log.ts";
import { PROVIDER_CALL_TIMEOUT_MS } from "./limits.ts";

type Row = Record<string, unknown>;

/** One refund, dispute or dispute fee, in the words the database keeps. */
export type Adjustment = {
  kind: "refund" | "dispute" | "fee";
  /** The provider's own number of it. */
  number: string;
  /** A refund is open, done or failed; a dispute open, won, lost or ended (its
   * outcome not reported); a fee done, or failed once it was given back. */
  state: "open" | "done" | "failed" | "won" | "lost" | "ended";
  /** In minor units of [currency]; both null when the amount was not reported. */
  amountCents: number | null;
  currency: string | null;
  /** The provider's day, as an ISO time; null when not reported. */
  at: string | null;
  /** One word of the provider; null when it said none. */
  reason: string | null;
};

/** What a provider was read to have of one payment, and the kinds whose whole
 * list was read: only for those does a missing entry say anything. A list that
 * was cut off, or holds something that cannot be read, is never among them. */
export type Reading = { list: Adjustment[]; complete: Array<"refund" | "dispute"> };

/** The provider could not be read. [refused]: it answered, and will answer the
 * same next time (a key without the right, a number it does not know); else it
 * was away and the report has to come again. */
export class AdjustmentsUnread extends Error {
  constructor(readonly refused: boolean, readonly status: number | null) {
    super(`refunds and disputes not read: ${status ?? "no answer"}`);
  }
}

/** The JSON at [url], or [AdjustmentsUnread]. */
export async function readJson(fetchFn: typeof fetch, url: string, token: string): Promise<Row> {
  let res: Response;
  try {
    res = await fetchFn(url, {
      headers: { Authorization: `Bearer ${token}` },
      signal: AbortSignal.timeout(PROVIDER_CALL_TIMEOUT_MS),
    });
  } catch {
    throw new AdjustmentsUnread(false, null);
  }
  if (!res.ok) {
    await res.body?.cancel();
    const passing = res.status >= 500 || res.status === 408 || res.status === 429;
    throw new AdjustmentsUnread(!passing, res.status);
  }
  try {
    return (await res.json()) as Row;
  } catch {
    throw new AdjustmentsUnread(false, res.status);
  }
}

/** The word [value] says, or null when it is no single word: a sentence could
 * name a person and is never handed on. */
export const reasonWord = (value: unknown): string | null =>
  typeof value === "string" && /^[A-Za-z0-9_.]{1,60}$/.test(value) ? value : null;

/** [value] as an ISO time, or null when it is none. */
export function isoTime(value: unknown): string | null {
  if (typeof value !== "string" && typeof value !== "number") return null;
  // Stripe counts seconds, the others write the time out.
  const time = new Date(typeof value === "number" ? value * 1000 : value);
  return Number.isNaN(time.getTime()) ? null : time.toISOString();
}

/** What an event says itself, replaced by what was [read] from the provider
 * for the same number: the reading is the newer word. Only "open" never
 * replaces a final state, as in the database: a list may be behind the event,
 * and a word of the provider nobody knows is read as open. */
export function readOver(told: Adjustment[], { list: read, complete }: Reading): Reading {
  const key = (a: Adjustment) => `${a.kind} ${a.number}`;
  const said = new Map(told.map((a) => [key(a), a]));
  const list = read.map((a) => a.state === "open" ? { ...a, state: said.get(key(a))?.state ?? a.state } : a);
  const known = new Set(read.map(key));
  return { list: [...told.filter((a) => !known.has(key(a))), ...list], complete };
}

/** Every entry of a provider's list, and whether that is really the whole list. */
export type Pages = { rows: Row[]; whole: boolean };

/** One page of a list as its entries; null when the answer holds no list. */
export const pageOf = (value: unknown): Row[] | null =>
  Array.isArray(value) ? value.filter((row) => row !== null && typeof row === "object") as Row[] : null;

/** What [pages] reads, or an empty list that is not whole when the provider
 * refuses it for good: a key may read refunds and not disputes, and one refused
 * list never takes the other one away. */
export async function unlessRefused(pages: Promise<Pages>): Promise<Pages> {
  try {
    return await pages;
  } catch (e) {
    if (e instanceof AdjustmentsUnread && e.refused) return { rows: [], whole: false };
    throw e;
  }
}

/** The [pages] of one [kind] as a reading, each entry read by [read]. An entry
 * that cannot be read may hold money, so the list then counts as cut off. */
export function readingOf(kind: "refund" | "dispute", { rows, whole }: Pages, read: (row: Row) => Adjustment[]): Reading {
  const entries = rows.map(read);
  return { list: entries.flat(), complete: whole && entries.every((e) => e.length > 0) ? [kind] : [] };
}

/** Both readings as one. */
export const together = (a: Reading, b: Reading): Reading => ({
  list: [...a.list, ...b.list],
  complete: [...a.complete, ...b.complete],
});

/** Whether a refund or a dispute in [state] took or holds money of its
 * payment, as the database counts it (payment_adjustment_holds). */
export const holdsMoney = (state: Adjustment["state"]): boolean => state !== "failed" && state !== "won";

/** Whether the complete list of the payment was read, and nothing in it of the
 * kind of [put] holds money, or [put] is the only one that does. A report that
 * came without a number can then stand for nothing else. */
export const noOtherHolds = ({ list, complete }: Reading, put: Adjustment): boolean =>
  put.kind !== "fee" && complete.includes(put.kind) &&
  !list.some((a) => a.kind === put.kind && a.number !== put.number && holdsMoney(a.state));

/** The one call this needs of the service role. */
type Db = {
  rpc: (fn: string, args: Row) => PromiseLike<{ data: unknown; error: unknown }>;
};

/** Keeps each of the [reading] on the payment [intentId]. False when one was not
 * kept: the function [fn] then has the provider report again, and what was kept
 * already stays one record. */
export async function putAdjustments(db: Db, fn: string, intentId: string, reading: Reading): Promise<boolean> {
  for (const a of reading.list) {
    const { data, error } = await db.rpc("payment_adjustment_put_v1", {
      p_intent_id: intentId,
      p_kind: a.kind,
      p_number: a.number,
      p_state: a.state,
      p_amount_cents: a.amountCents,
      p_currency: a.currency,
      p_occurred_at: a.at,
      p_reason: a.reason,
      p_whole_list_no_other_holds: noOtherHolds(reading, a),
    });
    if (error) {
      logLine("error", fn, "adjustment_not_kept", { number: a.number, error: describeError(error) });
      return false;
    }
    logLine("info", fn, "adjustment_kept", { kind: a.kind, number: a.number, state: a.state, payment: data });
  }
  return true;
}

/** A payment as the database knows it. */
export type KeptPayment = { id: string; provider: string; order_id: string };

/** What a provider says went back of a payment without a number of it: its
 * kind, and the reason a person reads. */
export type Unnumbered = { kind: "refund" | "dispute"; reason: string };

/** Keeps the whole report of [payment]: each of the [reading], and what was
 * only [told] as a sum when the reading names nothing of that kind (its list
 * was refused, or does not show it yet). That one is kept with its amount not
 * reported, and the first number read later takes it over. False when something
 * was not kept: the provider then has to report again. */
export async function keepReport(
  db: Db,
  fn: string,
  payment: KeptPayment,
  reading: Reading,
  told: Unnumbered[] = [],
): Promise<boolean> {
  if (!(await putAdjustments(db, fn, payment.id, reading))) return false;
  for (const { kind, reason } of told) {
    if (reading.list.some((a) => a.kind === kind)) continue;
    const { error } = await db.rpc("mark_payment_reversed", {
      p_provider: payment.provider,
      p_order_id: payment.order_id,
      p_reason: reason,
    });
    if (error) {
      logLine("error", fn, "reversal_record_failed", { error: describeError(error) });
      return false;
    }
    logLine("info", fn, "reversal_without_a_number", { kind });
  }
  return true;
}
