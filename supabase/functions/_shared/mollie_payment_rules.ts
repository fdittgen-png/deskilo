// SPDX-License-Identifier: AGPL-3.0-or-later
//
// mollie-webhook's rules on a fetched payment, apart from the server so they
// can be tested.
//
// #1639 -- the fetched payment must be the intent's: its metadata reference,
// its currency and amount, the method the intent was opened for (a Wero intent
// settles only a Wero payment). #3905 -- and a live payment under a live key:
// a test-mode payment never credits a ledger, unless the installation takes
// test payments; then the payment's mode is the key's.
//
// #3905 -- a paid payment Mollie shows charged back or refunded names a running
// total of each; the single ones stand in its own lists (mollie_adjustments.ts).

import { toMinor } from "../_shared/money.ts";
import { mollieKeyMode } from "../_shared/providers.ts";
import type { Unnumbered } from "./payment_adjustments.ts";

export type Intent = {
  workspace_id: string;
  provider: string;
  amount_cents: number;
  currency: string;
  reference: string;
};

/** Why the fetched [payment] is not the intent's, or null when it is. */
export function mismatch(
  intent: Intent,
  payment: Record<string, unknown>,
  key: string,
  allowTest = false,
): string | null {
  const metadata = (payment.metadata ?? {}) as Record<string, unknown>;
  if (metadata.reference !== intent.reference) return "reference";
  const amount = (payment.amount ?? {}) as Record<string, unknown>;
  const currency = String(amount.currency ?? "").toUpperCase();
  if (currency !== intent.currency.toUpperCase()) return "currency";
  const cents = toMinor(amount.value as string | undefined, currency);
  if (cents === null || cents !== intent.amount_cents) return "amount";
  if (intent.provider === "wero" && payment.method !== "wero") return "method";
  const mode = mollieKeyMode(key);
  if (allowTest ? payment.mode !== mode : mode !== "live" || payment.mode !== "live") return "mode";
  return null;
}

/** The running totals a fetched [payment] shows charged back and refunded, the
 * chargebacks first; the reason names the amount with its currency. */
export function reversalsOf(payment: Record<string, unknown>): Unnumbered[] {
  const totals = [["amountChargedBack", "dispute", "chargeback"], ["amountRefunded", "refund", "refund"]] as const;
  return totals.flatMap(([field, kind, word]) => {
    const amount = (payment[field] ?? {}) as Record<string, unknown>;
    const value = Number(amount.value ?? 0);
    if (!Number.isFinite(value) || value <= 0) return [];
    return [{ kind, reason: `${word} ${String(amount.value)} ${String(amount.currency ?? "").toUpperCase()}`.trim() }];
  });
}
