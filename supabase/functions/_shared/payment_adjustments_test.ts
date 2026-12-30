// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What each payment provider's refunds and disputes are read as, and how they
// are kept: each by its own number, with the sign that nothing else holds money
// only after a complete list.
import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { AdjustmentsUnread, holdsMoney, noOtherHolds, putAdjustments, type Reading, readOver, reasonWord } from "./payment_adjustments.ts";
import { mollieChargeback, mollieRefund, readMollieAdjustments } from "./mollie_adjustments.ts";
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

Deno.test("every record carries the provider's day and its one word, of each provider", () => {
  const [seconds, day, iso] = [1767225600, "2026-01-01T01:00:00+01:00", "2026-01-01T00:00:00.000Z"];
  const told = [
    stripeRefund({ id: "re_1", created: seconds, reason: "duplicate" }),
    stripeDispute({ id: "dp_1", created: seconds, reason: "fraudulent", balance_transactions: [{ id: "txn_1", fee: 5, currency: "eur", created: seconds }] }),
    mollieRefund({ id: "re_1", createdAt: day, description: "for a person" }),
    mollieChargeback({ id: "chb_1", createdAt: day, reason: { code: "AC01", description: "for a person" } }),
    paypalRefund({ id: "R", create_time: day }, undefined, "REFUND"),
    paypalDispute({ dispute_id: "PP-D-1", create_time: day, reason: "UNAUTHORISED" }),
  ].flat();
  assertEquals(told.map((a) => a.at), told.map(() => iso));
  assertEquals(told.map((a) => a.reason), ["duplicate", "fraudulent", "dispute", null, "AC01", "REFUND", "UNAUTHORISED"]);
});

Deno.test("the exact amount, in currencies of two, no and three decimals, of each provider", () => {
  const written: Array<[string, string, number]> = [["12.34", "EUR", 1234], ["1234", "JPY", 1234], ["1.234", "KWD", 1234]];
  for (const [value, currency, minor] of written) {
    const told = [
      ...paypalRefund({ id: "R", amount: { value, currency_code: currency } }),
      ...paypalDispute({ dispute_id: "PP-D-1", dispute_amount: { value, currency_code: currency } }),
      ...mollieRefund({ id: "re_1", amount: { value, currency } }),
      ...mollieChargeback({ id: "chb_1", amount: { value, currency } }),
      // Stripe counts in the smallest unit already: nothing is converted.
      ...stripeRefund({ id: "re_1", amount: minor, currency: currency.toLowerCase() }),
      ...stripeDispute({ id: "dp_1", amount: minor, currency: currency.toLowerCase() }),
    ];
    assertEquals(told.map((a) => [a.amountCents, a.currency]), told.map(() => [minor, currency]));
  }
  const without = [...paypalRefund({ id: "R" }), ...mollieRefund({ id: "re_1" }), ...stripeRefund({ id: "re_1" })];
  assertEquals(without.map((a) => [a.amountCents, a.currency]), without.map(() => [null, null]));
});

Deno.test("Mollie and PayPal: every word for the state of a refund", () => {
  assertEquals(["refunded", "failed", "canceled", "queued", "pending", "processing"].map((status) => mollieRefund({ id: "re_1", status })[0].state),
    ["done", "failed", "failed", "open", "open", "open"]);
  assertEquals(["COMPLETED", "PENDING", "FAILED", "CANCELLED"].map((status) => paypalRefund({ id: "R", status })[0].state),
    ["done", "open", "failed", "failed"]);
});

Deno.test("a list that was cut off or holds what cannot be read is never complete", async () => {
  const amount = { value: "1.00", currency: "EUR" };
  const stripe = async (refunds: Row) => (await readStripeAdjustments(provider({ "/v1/refunds": refunds, "/v1/disputes": { data: [] } }), "https://stripe.test", "k", "pi_1")).complete;
  assertEquals(await stripe({ data: [] }), ["refund", "dispute"]);
  assertEquals(await stripe({ data: [], has_more: true }), ["dispute"]);
  assertEquals(await stripe({ data: [{ amount: 5 }] }), ["dispute"]);
  assertEquals(await stripe({}), ["dispute"]);
  const mollie = async (refunds: Row) => (await readMollieAdjustments(provider({ "/v2/payments/tr_1/refunds": refunds,
    "/v2/payments/tr_1/chargebacks": { _embedded: { chargebacks: [] } } }), "live_k", "tr_1")).complete;
  const _embedded = { refunds: [{ id: "re_1", status: "failed", amount }] };
  assertEquals(await mollie({ _embedded, _links: { next: null } }), ["refund", "dispute"]);
  assertEquals(await mollie({ _embedded, _links: { next: { href: "https://elsewhere.test/v2" } } }), ["dispute"]);
  assertEquals(await mollie({}), ["dispute"]);
  const paypal = async (order: Row, disputes: Row) => (await readPaypalAdjustments(provider({ "/v2/checkout/orders/O-1": order, "/v1/customer/disputes": disputes }),
    "https://paypal.test", "t", "O-1", "CAP-1")).complete;
  const captured = { purchase_units: [{ payments: { captures: [{ id: "CAP-1" }] } }] };
  assertEquals(await paypal(captured, { items: [] }), ["refund", "dispute"]);
  assertEquals(await paypal({ purchase_units: [{}] }, { items: [], links: [{ rel: "next" }] }), []);
  assertEquals(await paypal({}, {}), []);
});

Deno.test("one list refused for good leaves the other one standing, a passing failure does not", async () => {
  const read = (disputes: number) => readStripeAdjustments(provider({ "/v1/refunds": { data: [{ id: "re_1", status: "succeeded" }] }, "/v1/disputes": disputes }), "https://stripe.test", "k", "pi_1");
  for (const status of [400, 401, 403, 404]) {
    const reading = await read(status);
    assertEquals([reading.list.length, reading.complete], [1, ["refund"]]);
  }
  for (const status of [408, 429, 500, 503]) await assertRejects(() => read(status), AdjustmentsUnread);
});

Deno.test("nothing else holds money: said only of a complete list, of the same kind and of another number", () => {
  const one = (kind: "refund" | "dispute", number: string, state: "open" | "done" | "failed" | "won" | "lost" | "ended") =>
    ({ kind, number, state, amountCents: 5, currency: "EUR", at: null, reason: null });
  const [failed, failedToo, held] = [one("refund", "re_1", "failed"), one("refund", "re_2", "failed"), one("refund", "re_3", "done")];
  const says = (complete: Reading["complete"], ...list: Reading["list"]) => list.map((a) => noOtherHolds({ list, complete }, a));
  assertEquals(says(["refund"], failed, failedToo), [true, true]);
  assertEquals(says([], failed, failedToo), [false, false]);
  assertEquals(says(["dispute"], failed), [false]);
  assertEquals(says(["refund"], failed, held), [false, true]);
  assertEquals(says(["refund"], failed, one("dispute", "dp_1", "open")), [true, false]);
  assertEquals((["open", "done", "lost", "ended", "failed", "won"] as const).map(holdsMoney), [true, true, true, true, false, false]);
});

Deno.test("kept one by one: the reading speaks over the event, and the sign of the complete list goes with each", async () => {
  const one = (number: string, state: "done" | "failed" | "open") => ({ ...stripeRefund({ id: number, amount: 5, currency: "eur" })[0], state });
  const sent = async (reading: Reading, fail = false) => {
    const calls: Row[] = [];
    const db = { rpc: (_: string, args: Row) => { calls.push(args); return Promise.resolve({ data: "reversed", error: fail ? { message: "at rest" } : null }); } };
    const all = await putAdjustments(db, "test", "i-1", reading);
    return [all, calls.map((c) => `${c.p_number} ${c.p_state} ${c.p_whole_list_no_other_holds}`)];
  };
  const read = (...list: Reading["list"]): Reading => ({ list, complete: ["refund"] });
  assertEquals(await sent(readOver([one("re_1", "open")], read(one("re_1", "failed")))), [true, ["re_1 failed true"]]);
  assertEquals(await sent(readOver([one("re_9", "open")], read(one("re_1", "failed")))), [true, ["re_9 open true", "re_1 failed false"]]);
  assertEquals(await sent(readOver([one("re_1", "done")], read(one("re_1", "open")))), [true, ["re_1 done true"]]);
  assertEquals(await sent({ list: [one("re_1", "failed")], complete: [] }), [true, ["re_1 failed false"]]);
  assertEquals(await sent(read(one("re_1", "done"), one("re_2", "done")), true), [false, ["re_1 done false"]]);
  assertEquals([reasonWord("fraudulent"), reasonWord("sent by a person")], ["fraudulent", null]);
});
