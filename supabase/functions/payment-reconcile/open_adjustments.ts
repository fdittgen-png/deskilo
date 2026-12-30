// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A payment that is recorded and has a refund or a dispute still open: its
// refunds and disputes are asked of the provider again, by the number the
// provider gave the payment. The payment itself is not asked for: it was
// settled, and nothing here settles or ends it.
import { paypalApi } from "../_shared/providers.ts";
import type { Reading } from "../_shared/payment_adjustments.ts";
import { readMollieAdjustments } from "../_shared/mollie_adjustments.ts";
import { readPaypalAdjustments } from "../_shared/paypal_adjustments.ts";
import { readStripeAdjustments, stripeApi } from "../_shared/stripe_adjustments.ts";
import { type Decision, type OpenIntent, paypalAccount, type ReadDeps, unreadable, unreadOf } from "./readers.ts";

type Row = Record<string, unknown>;

/** The lists of [intent] at its provider, or why they are not asked for. */
async function listsOf(intent: OpenIntent, cfg: Row, deps: ReadDeps): Promise<Reading | Decision> {
  switch (intent.provider) {
    case "stripe": {
      const key = String(cfg.secret_key ?? deps.env("STRIPE_SECRET_KEY") ?? "");
      if (!key) return unreadable("not_configured");
      return await readStripeAdjustments(deps.fetch, stripeApi(deps.env), key, intent.capture_id ?? "");
    }
    case "mollie":
    case "wero": {
      const key = String(cfg.api_key ?? deps.env("MOLLIE_API_KEY") ?? "");
      if (!key) return unreadable("not_configured");
      return await readMollieAdjustments(deps.fetch, key, intent.order_id);
    }
    case "paypal": {
      const account = await paypalAccount(cfg, deps);
      if ("kind" in account) return account;
      return await readPaypalAdjustments(deps.fetch, paypalApi(account.env), account.token, intent.order_id, intent.capture_id ?? null);
    }
    default:
      return { kind: "left" };
  }
}

/** What the provider says now of the refunds and disputes of [intent]. A
 * provider that tells nothing of them, not even an empty list, refused. */
export async function readOpenAdjustments(intent: OpenIntent, cfg: Row, deps: ReadDeps): Promise<Decision> {
  try {
    const reading = await listsOf(intent, cfg, deps);
    if ("kind" in reading) return reading;
    if (reading.list.length + reading.complete.length === 0) return unreadable("refused");
    return { kind: "adjustments", back: { reading, sums: [] } };
  } catch (e) {
    // handled: the run records the reason with the payment and logs how many.
    return unreadOf(e);
  }
}
