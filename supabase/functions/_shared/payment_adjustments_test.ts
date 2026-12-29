// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What each payment provider's refunds and disputes are read as, and how they
// are kept: each by its own number, and "the only one" only after a whole list.
import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { AdjustmentsUnread, putAdjustments, type Reading, readOver, reasonWord } from "./payment_adjustments.ts";
import { readMollieAdjustments } from "./mollie_adjustments.ts";
import { paypalDispute, paypalRefund, readPaypalAdjustments } from "./paypal_adjustments.ts";
import { readStripeAdjustments, stripeDispute, stripeRefund } from "./stripe_adjustments.ts";

type Row = Record<string, unknown>;

/** A provider that answers [pages] by path and query, and 404 for the rest. */
const provider = (pages: Record<string, Row | number>) =>
  ((input: string) => {
    const url = new URL(input);
    const page = pages[url.pathname + url.search] ?? pages[url.pathname] ?? 404;
    return Promise.resolve(typeof page === "number" ? new Response("", { status: page }) : Response.json(page));
  }) as unknown as typeof fetch;
/** The [reading] as "kind number state amount currency". */
const words = (reading: Reading) => reading.list.map((a) => [a.kind, a.number, a.state, a.amountCents, a.currency].join(" "));

Deno.test("Stripe: the states of a refund and of a dispute, won and lost", () => {
  const refund = (status: string) => stripeRefund({ id: "re_1", status, amount: 1, currency: "eur" })[0].state;
  assertEquals(["succeeded", "failed", "canceled", "pending", "requires_action"].map(refund), ["done", "failed", "failed", "open", "open"]);
  const dispute = (status: string) => stripeDispute({ id: "dp_1", status, amount: 1, currency: "eur" })[0].state;
  assertEquals(["won", "warning_closed", "prevented", "lost", "needs_response", "warning_under_review", "appeal_under_review"].map(dispute),
    ["won", "won", "won", "lost", "open", "open", "open"]);
});

Deno.test("Stripe: the fee stated for a dispute is a record of its own, failed once it was given back", () => {
  const fees = (back: number) => stripeDispute({ id: "dp_1", status: "won", amount: 1200, currency: "eur",
    balance_transactions: [{ id: "txn_1", fee: 1500, currency: "eur" }, { id: "txn_2", fee: back, currency: "eur" }] })
    .slice(1).map((a) => `${a.kind} ${a.number} ${a.state} ${a.amountCents}`);
  assertEquals(fees(0), ["fee txn_1 done 1500"]);
  assertEquals(fees(-1500), ["fee txn_1 failed 1500"]);
});

Deno.test("Stripe: a list longer than a page is read to its end", async () => {
  const of = "payment_intent=pi_1&limit=100";
  const refund = (id: string, amount: number) => ({ id, status: "succeeded", amount, currency: "eur", created: 1767225600 });
  const reading = await readStripeAdjustments(provider({
    [`/v1/refunds?${of}`]: { data: [refund("re_2", 3000)], has_more: true },
    [`/v1/refunds?${of}&starting_after=re_2`]: { data: [refund("re_1", 2000)], has_more: false },
    "/v1/disputes": { data: [] },
  }), "https://stripe.test", "k", "pi_1");
  assertEquals(words(reading), ["refund re_2 done 3000 EUR", "refund re_1 done 2000 EUR"]);
  assertEquals([reading.list[0].at, reading.complete], ["2026-01-01T00:00:00.000Z", ["refund", "dispute"]]);
});

Deno.test("Mollie: refunds by their state, a chargeback open until it was reversed", async () => {
  const amount = { value: "20.00", currency: "EUR" };
  const reading = await readMollieAdjustments(provider({
    "/v2/payments/tr_1/refunds": { _embedded: { refunds: ["refunded", "processing", "failed"].map((status, i) => ({ id: `re_${i}`, status, amount })) } },
    "/v2/payments/tr_1/chargebacks": { _embedded: { chargebacks: [{ id: "chb_1", amount, reversedAt: "2026-12-02T10:00:00+00:00" }, { id: "chb_2", amount }] } },
  }), "live_k", "tr_1");
  assertEquals(words(reading), ["refund re_0 done 2000 EUR", "refund re_1 open 2000 EUR", "refund re_2 failed 2000 EUR",
    "dispute chb_1 won 2000 EUR", "dispute chb_2 open 2000 EUR"]);
});

Deno.test("PayPal: a dispute is lost only by the known word, and never taken as won", () => {
  const state = (status: string, outcome_code?: string) => paypalDispute({ dispute_id: "PP-D-1", status, dispute_outcome: { outcome_code } })[0].state;
  assertEquals([state("RESOLVED", "RESOLVED_BUYER_FAVOUR"), state("RESOLVED", "ANOTHER_WORD"), state("RESOLVED"), state("UNDER_REVIEW")],
    ["lost", "ended", "ended", "open"]);
  assertEquals([paypalRefund({ id: "R", status: "NEW_WORD" })[0].state, paypalRefund({ id: "R", status: "NEW_WORD" }, "done")[0].state], ["open", "done"]);
});

Deno.test("PayPal: refunds from the order, disputes one by one; an account that may not read disputes tells no whole list", async () => {
  const amount = { value: "20.00", currency_code: "EUR" };
  const order = { purchase_units: [{ payments: { refunds: [{ id: "REF-1", status: "COMPLETED", amount }] } }] };
  const read = (pages: Record<string, Row | number>) => readPaypalAdjustments(provider({ "/v2/checkout/orders/O-1": order, ...pages }), "https://paypal.test", "t", "O-1", "CAP-1");
  const whole = await read({
    "/v1/customer/disputes": { items: [{ dispute_id: "PP-D-1" }] },
    "/v1/customer/disputes/PP-D-1": { dispute_id: "PP-D-1", status: "OPEN", dispute_amount: amount },
  });
  assertEquals([words(whole), whole.complete], [["refund REF-1 done 2000 EUR", "dispute PP-D-1 open 2000 EUR"], ["refund", "dispute"]]);
  assertEquals((await read({ "/v1/customer/disputes": 403 })).complete, ["refund"]);
  const away = await assertRejects(() => read({ "/v1/customer/disputes": 503 }), AdjustmentsUnread);
  assertEquals(away.refused, false);
});

Deno.test("kept one by one: the reading speaks over the event, and the only one of a whole list says so", async () => {
  const one = (number: string, state: "done" | "failed" | "open") => ({ ...stripeRefund({ id: number, amount: 5, currency: "eur" })[0], state });
  const sent = async (reading: Reading, fail = false) => {
    const calls: Row[] = [];
    const db = { rpc: (_: string, args: Row) => { calls.push(args); return Promise.resolve({ data: "reversed", error: fail ? { message: "at rest" } : null }); } };
    const all = await putAdjustments(db, "test", "i-1", reading);
    return [all, calls.map((c) => `${c.p_number} ${c.p_state} ${c.p_only_one}`)];
  };
  const read = (...list: Reading["list"]): Reading => ({ list, complete: ["refund"] });
  assertEquals(await sent(readOver([one("re_1", "open")], read(one("re_1", "failed")))), [true, ["re_1 failed true"]]);
  assertEquals(await sent(readOver([one("re_9", "open")], read(one("re_1", "failed")))), [true, ["re_9 open false", "re_1 failed false"]]);
  assertEquals(await sent({ list: [one("re_1", "failed")], complete: [] }), [true, ["re_1 failed false"]]);
  assertEquals(await sent(read(one("re_1", "done"), one("re_2", "done")), true), [false, ["re_1 done false"]]);
  assertEquals([reasonWord("fraudulent"), reasonWord("sent by a person")], ["fraudulent", null]);
});
