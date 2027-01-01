// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The recovery and refunds: a payment that was refunded or disputed before
// anybody told of it is settled and its refunds and disputes are kept, and what
// is still open is asked for again by the number the provider gave the payment.
import { assertEquals } from "jsr:@std/assert@1";
import { handle, RECONCILE_SECRET_HEADER } from "./index.ts";
import { intentsFake } from "../_shared/testing/intents_fake.ts";

type Row = Record<string, unknown>;

const eur = (value: string) => ({ value, currency: "EUR" });
const pay = (value: string) => ({ value, currency_code: "EUR" });

/** The attempt or payment the claim hands over, of [provider]. */
const intent = (provider: string, over: Row = {}): Row => ({
  id: "i-1", provider, order_id: "ORD-1", capture_id: null, amount_cents: 10000, currency: "EUR", reference: "PAY-1", status: "created", ...over,
});

/** One run over [row]: `asked` holds each path the provider was asked, `result`
 * what the run records. A page that is a number is a status without a body. */
async function run(row: Row, credentials: Row, pages: Record<string, Row | number>, rpcErrors: Record<string, string> = {}) {
  const f = intentsFake({ rows: [row], credentials, rpcErrors });
  const claim = { ...row, ask: row.status === "created" ? "payment" : "adjustments" };
  const inner = f.admin.rpc;
  const calls: Array<{ fn: string; args: Row }> = [];
  let claimed = false;
  f.admin.rpc = (fn: string, args: Row) => {
    calls.push({ fn, args });
    if (fn === "payment_reconciliation_begin_v1") return Promise.resolve({ data: "2026-12-29T10:00:00+00:00", error: null });
    if (fn === "payment_reconciliation_finish_v1") return Promise.resolve({ data: true, error: null });
    if (fn !== "payment_reconciliation_claim_v1") return inner(fn, args);
    const data = claimed ? [] : [{ workspace_id: "ws-1", lease_token: "l", intents: [claim] }];
    claimed = true;
    return Promise.resolve({ data, error: null });
  };
  const asked: string[] = [];
  const res = await handle(new Request("http://x", { method: "POST", headers: { [RECONCILE_SECRET_HEADER]: "s" } }), {
    service: () => f.admin,
    env: (n) => n === "PAYMENT_RECONCILE_SECRET" ? "s" : undefined,
    now: () => 1_800_000_000_000,
    fetch: ((input: string) => {
      const path = new URL(input).pathname;
      asked.push(path);
      const page = path === "/v1/oauth2/token" ? { access_token: "t" } : pages[path] ?? 404;
      return Promise.resolve(typeof page === "number" ? new Response("", { status: page }) : Response.json(page));
    }) as typeof fetch,
  });
  assertEquals(res.status, 200);
  const result = calls.find((c) => c.fn === "payment_reconciliation_finish_v1")!.args.p_result as Row;
  return { f, asked, calls, result, status: f.rows[0].status };
}

const STRIPE = { secret_key: "sk_live_1" };
const MOLLIE = { api_key: "live_k" };
const PAYPAL = { client_id: "c", secret: "s", env: "live" };
const session = { id: "ORD-1", livemode: true, status: "complete", payment_status: "paid", amount_total: 10000, currency: "eur", payment_intent: "pi_1" };
const stripePaid = (charge: Row) => ({ "/v1/checkout/sessions/ORD-1": session, "/v1/payment_intents/pi_1": { id: "pi_1", status: "succeeded", latest_charge: charge } });
const stripeRefund = (id: string, amount: number, status = "succeeded") => ({ id, status, amount, currency: "eur" });
const molliePaid = (totals: Row) => ({ "/v2/payments/ORD-1": { id: "ORD-1", status: "paid", mode: "live", amount: eur("100.00"), metadata: { reference: "PAY-1" }, ...totals } });
const paypalOrder = (status: string, refunds: Row[]) => ({ "/v2/checkout/orders/ORD-1": { id: "ORD-1", status: "COMPLETED",
  purchase_units: [{ payments: { captures: [{ id: "CAP-1", status, amount: pay("100.00") }], refunds } }] } });

Deno.test("Stripe: a payment nobody told of that was refunded and disputed is settled, and each one is kept", async () => {
  const { f, status, result, calls } = await run(intent("stripe"), STRIPE, {
    ...stripePaid({ amount_refunded: 5000, disputed: true }),
    "/v1/refunds": { data: [stripeRefund("re_1", 2000), stripeRefund("re_2", 3000)] },
    "/v1/disputes": { data: [{ id: "dp_1", status: "won", amount: 100, currency: "eur" }] },
  });
  assertEquals([f.kept(), status], [["refund re_1 done 2000 EUR", "refund re_2 done 3000 EUR", "dispute dp_1 won 100 EUR"], "reversed"]);
  assertEquals([result.settled, result.unreadable], [1, []]);
  assertEquals(calls.filter((c) => c.fn === "settle_online_payment").length, 1);
  assertEquals(calls.find((c) => c.fn === "payment_reconciliation_claim_v1")!.args.p_with_adjustments, true);
});

Deno.test("Mollie: a refunded payment is settled and its refund kept", async () => {
  const { f, status, result } = await run(intent("mollie"), MOLLIE, {
    ...molliePaid({ amountRefunded: eur("20.00") }),
    "/v2/payments/ORD-1/refunds": { _embedded: { refunds: [{ id: "re_1", status: "refunded", amount: eur("20.00") }] } },
    "/v2/payments/ORD-1/chargebacks": { _embedded: { chargebacks: [] } },
  });
  assertEquals([f.kept(), status, result.settled], [["refund re_1 done 2000 EUR"], "reversed", 1]);
});

Deno.test("PayPal: a refunded capture is money that came: settled, its refund and its dispute kept", async () => {
  for (const word of ["REFUNDED", "PARTIALLY_REFUNDED", "COMPLETED"]) {
    const { f, status, result } = await run(intent("paypal"), PAYPAL, {
      ...paypalOrder(word, [{ id: "REF-1", status: "COMPLETED", amount: pay("20.00") }]),
      "/v1/customer/disputes": { items: [{ dispute_id: "PP-D-1" }] },
      "/v1/customer/disputes/PP-D-1": { dispute_id: "PP-D-1", status: "OPEN", dispute_amount: pay("80.00") },
    });
    assertEquals([f.kept(), status, result.settled], [["refund REF-1 done 2000 EUR", "dispute PP-D-1 open 8000 EUR"], "reversed", 1], word);
  }
});

Deno.test("while the access is missing a payment is named and left; with it set again the payment is settled with its refund and its dispute, whose messages nobody could read", async () => {
  const cases: Array<[string, Row, Record<string, Row>, string[]]> = [
    ["stripe", STRIPE, {
      ...stripePaid({ amount_refunded: 2000, disputed: true }),
      "/v1/refunds": { data: [stripeRefund("re_1", 2000)] },
      "/v1/disputes": { data: [{ id: "dp_1", status: "needs_response", amount: 8000, currency: "eur" }] },
    }, ["refund re_1 done 2000 EUR", "dispute dp_1 open 8000 EUR"]],
    ["mollie", MOLLIE, {
      ...molliePaid({ amountRefunded: eur("20.00"), amountChargedBack: eur("80.00") }),
      "/v2/payments/ORD-1/refunds": { _embedded: { refunds: [{ id: "re_1", status: "refunded", amount: eur("20.00") }] } },
      "/v2/payments/ORD-1/chargebacks": { _embedded: { chargebacks: [{ id: "chb_1", amount: eur("80.00") }] } },
    }, ["refund re_1 done 2000 EUR", "dispute chb_1 open 8000 EUR"]],
    ["paypal", PAYPAL, {
      ...paypalOrder("PARTIALLY_REFUNDED", [{ id: "REF-1", status: "COMPLETED", amount: pay("20.00") }]),
      "/v1/customer/disputes": { items: [{ dispute_id: "PP-D-1" }] },
      "/v1/customer/disputes/PP-D-1": { dispute_id: "PP-D-1", status: "OPEN", dispute_amount: pay("80.00") },
    }, ["refund REF-1 done 2000 EUR", "dispute PP-D-1 open 8000 EUR"]],
  ];
  for (const [provider, access, pages, kept] of cases) {
    const without = await run(intent(provider), {}, pages);
    assertEquals([without.status, without.asked, without.result.unreadable], ["created", [], [{ intent: "i-1", reason: "not_configured" }]], provider);
    const again = await run(intent(provider), access, pages);
    assertEquals([again.f.kept(), again.status, again.result.settled], [kept, "reversed", 1], provider);
  }
});

Deno.test("a payment with one dispute still open: a refund whose message was missed is found with it", async () => {
  const { f, asked } = await run(intent("stripe", { status: "reversed", capture_id: "pi_1" }), STRIPE, {
    "/v1/refunds": { data: [stripeRefund("re_missed", 2000)] },
    "/v1/disputes": { data: [{ id: "dp_1", status: "needs_response", amount: 8000, currency: "eur" }] },
  });
  assertEquals([f.kept(), asked], [["refund re_missed done 2000 EUR", "dispute dp_1 open 8000 EUR"], ["/v1/refunds", "/v1/disputes"]]);
});

Deno.test("lists that are refused for good: the sums are kept without a number, and the payment is settled", async () => {
  const { f, status } = await run(intent("stripe"), STRIPE, stripePaid({ amount_refunded: 5000, disputed: true }));
  assertEquals([f.kept(), status], [["dispute - open ?", "refund - done ?"], "reversed"]);
});

Deno.test("lists that cannot be read now, or a record that is not kept: nothing is settled, so it is asked again", async () => {
  const away = await run(intent("stripe"), STRIPE, { ...stripePaid({ amount_refunded: 5000 }), "/v1/refunds": 503 });
  assertEquals([away.status, away.result.settled, away.result.unreadable], ["created", 0, [{ intent: "i-1", reason: "unreachable" }]]);
  const rest = await run(intent("stripe"), STRIPE, { ...stripePaid({ amount_refunded: 5000 }), "/v1/refunds": { data: [stripeRefund("re_1", 5000)] } }, { payment_adjustment_put_v1: "at rest" });
  assertEquals([rest.status, rest.result.unreadable], ["created", [{ intent: "i-1", reason: "record_failed" }]]);
});

Deno.test("what is still open is asked again by the payment's number, and the payment itself is not", async () => {
  const stripe = await run(intent("stripe", { status: "reversed", capture_id: "pi_1" }), STRIPE, {
    "/v1/refunds": { data: [] }, "/v1/disputes": { data: [{ id: "dp_1", status: "won", amount: 10000, currency: "eur" }] },
  });
  assertEquals([stripe.f.kept(), stripe.status], [["dispute dp_1 won 10000 EUR"], "captured"]);
  assertEquals(stripe.asked, ["/v1/refunds", "/v1/disputes"]);
  assertEquals([stripe.result.read, stripe.result.settled, stripe.result.left, stripe.result.read_items], [1, 0, 1, [{ intent: "i-1" }]]);

  const mollie = await run(intent("wero", { status: "reversed", capture_id: "ORD-1" }), MOLLIE, {
    "/v2/payments/ORD-1/refunds": { _embedded: { refunds: [{ id: "re_1", status: "failed", amount: eur("20.00") }] } },
    "/v2/payments/ORD-1/chargebacks": { _embedded: { chargebacks: [] } },
  });
  assertEquals([mollie.f.kept(), mollie.status], [["refund re_1 failed 2000 EUR"], "captured"]);

  const paypal = await run(intent("paypal", { status: "reversed", capture_id: "CAP-1" }), PAYPAL, {
    ...paypalOrder("COMPLETED", []),
    "/v1/customer/disputes": { items: [{ dispute_id: "PP-D-1" }] },
    "/v1/customer/disputes/PP-D-1": { dispute_id: "PP-D-1", status: "RESOLVED", dispute_amount: pay("100.00"), dispute_outcome: { outcome_code: "RESOLVED_BUYER_FAVOUR" } },
  });
  assertEquals([paypal.f.kept(), paypal.status], [["dispute PP-D-1 lost 10000 EUR"], "reversed"]);
  for (const one of [stripe, mollie, paypal]) assertEquals(one.calls.some((c) => c.fn === "settle_online_payment"), false);
});

Deno.test("an open dispute that cannot be asked for is named with its reason and left", async () => {
  const of = (row: Row, credentials: Row, pages: Record<string, Row | number>) => run(row, credentials, pages).then((r) => (r.result.unreadable as Row[]).map((u) => u.reason));
  const open = { status: "reversed", capture_id: "pi_1" };
  assertEquals(await of(intent("stripe", open), {}, {}), ["not_configured"]);
  assertEquals(await of(intent("stripe", open), STRIPE, { "/v1/refunds": 403, "/v1/disputes": 403 }), ["refused"]);
  assertEquals(await of(intent("stripe", open), STRIPE, { "/v1/refunds": 503, "/v1/disputes": 503 }), ["unreachable"]);
  assertEquals(await of(intent("mollie", open), {}, {}), ["not_configured"]);
  assertEquals(await of(intent("paypal", open), {}, {}), ["not_configured"]);
});
