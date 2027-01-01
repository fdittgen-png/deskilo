// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refund or a dispute at PayPal is kept on its payment by PayPal's own
// number. The payment is found by the capture, the order or the attempt the
// event names; a refund of a capture nobody knows yet is placed by the business
// whose own webhook verifies the message, or comes again. A dispute that names
// no capture of ours is left alone.
import { assertEquals } from "jsr:@std/assert@1";
import { handle } from "./index.ts";
import { intentsFake } from "../_shared/testing/intents_fake.ts";

type Row = Record<string, unknown>;

const INTENT = "00000000-0000-4000-8000-000000005743";
const CONFIG = { client_id: "c", secret: "s", env: "live", webhook_id: "wh-1" };
const OURS = { workspace_id: "ws-1", config: CONFIG };
const OTHER = { workspace_id: "ws-other", config: { client_id: "x", secret: "s", env: "live", webhook_id: "wh-other" } };

/** The books with one payment of 100, captured unless [over] says other. */
const books = (over: Row = {}, more: Partial<Parameters<typeof intentsFake>[0]> = {}) =>
  intentsFake({
    rows: [{ id: INTENT, provider: "paypal", order_id: "O-1", capture_id: "CAP-1", workspace_id: "ws-1", amount_cents: 10000, currency: "EUR", reference: "PAY-1", status: "captured", ...over }],
    credentials: CONFIG,
    businesses: [OTHER, OURS],
    ...more,
  });
/** An attempt whose capture is not recorded yet. */
const early = { status: "created", capture_id: null };

const eur = (value: string) => ({ value, currency_code: "EUR" });
const refund = (id: string, value: string, status = "COMPLETED") => ({ id, status, amount: eur(value), create_time: "2026-12-01T10:00:00Z" });
const dispute = (status: string, outcome_code?: string) => ({ dispute_id: "PP-D-1", status, dispute_amount: eur("100.00"), create_time: "2026-12-01T10:00:00Z",
  disputed_transactions: [{ seller_transaction_id: "CAP-1" }], ...(outcome_code ? { dispute_outcome: { outcome_code } } : {}) });
/** An event of the refund [one], which names its capture by its `up` link. */
const refundEvent = (type: string, one: Row, over: Row = {}) => ({ event_type: type, resource: { ...one, links: [{ rel: "up", href: "https://api.paypal.com/v2/payments/captures/CAP-1" }], ...over } });

/** The time every message here is delivered at. */
const NOW = Date.parse("2026-12-02T10:00:00Z");
/** The parts of a signature as PayPal sends them, with [over] in their place. */
const signed = (over: Record<string, string> = {}): Record<string, string> => ({
  "paypal-transmission-id": "tr-1", "paypal-transmission-time": "2026-12-02T09:59:00Z", "paypal-transmission-sig": "sig",
  "paypal-cert-url": "https://api.paypal.com/v1/notifications/certs/CERT-1", "paypal-auth-algo": "SHA256withRSA", ...over,
});

/** PayPal as it answers: [pages] by path, a number is a status without a body.
 * It verifies a message for the webhook [verifies]. `asked` holds each path it
 * was asked, `accounts` how often the accounts were read. */
async function call(
  f: ReturnType<typeof books>, event: unknown, pages: Record<string, Row | number> = {}, verifies = "wh-1",
  { headers = signed(), now = () => NOW, onAsk = () => {} }: { headers?: Record<string, string>; now?: () => number; onAsk?: () => void } = {},
) {
  const asked: string[] = [];
  let accounts = 0;
  const admin = { rpc: f.admin.rpc, from: (table: string) => {
    if (table === "payment_credentials") accounts++;
    return f.admin.from(table);
  } };
  const res = await handle(new Request("http://x/paypal-webhook", { method: "POST", headers, body: JSON.stringify(event) }), {
    // deno-lint-ignore no-explicit-any
    admin: () => admin as any,
    now,
    env: () => undefined,
    allowTest: () => false,
    fetch: ((input: string, init?: RequestInit) => {
      const path = new URL(input).pathname;
      asked.push(path);
      onAsk();
      assertEquals(init?.signal instanceof AbortSignal, true, `${path} is asked without a time limit`);
      if (path in pages) {
        const page = pages[path];
        return Promise.resolve(typeof page === "number" ? new Response("", { status: page }) : Response.json(page));
      }
      if (path === "/v1/oauth2/token") return Promise.resolve(Response.json({ access_token: "t" }));
      if (path.endsWith("/verify-webhook-signature")) {
        const id = JSON.parse(String(init?.body)).webhook_id;
        return Promise.resolve(Response.json({ verification_status: id === verifies ? "SUCCESS" : "FAILURE" }));
      }
      return Promise.resolve(new Response("", { status: 404 }));
    }) as typeof fetch,
  });
  return { status: res.status, asked, accounts };
}
/** The order with [refunds], and the disputes of its capture. */
const pages = (refunds: Row[], disputes: Row[] = []): Record<string, Row> => ({
  "/v2/checkout/orders/O-1": { id: "O-1", purchase_units: [{ payments: { captures: [{ id: "CAP-1" }], refunds } }] },
  "/v1/customer/disputes": { items: disputes.map((d) => ({ dispute_id: d.dispute_id })) },
  ...Object.fromEntries(disputes.map((d) => [`/v1/customer/disputes/${d.dispute_id}`, d])),
});

Deno.test("two refunds are two records, and the same report twice changes nothing", async () => {
  const f = books();
  const both = pages([refund("REF-2", "30.00"), refund("REF-1", "20.00")]);
  for (let i = 0; i < 2; i++) assertEquals((await call(f, refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00")), both)).status, 200);
  assertEquals([f.kept(), f.rows[0].status], [["refund REF-2 done 3000 EUR", "refund REF-1 done 2000 EUR"], "reversed"]);
});

Deno.test("a refund that is pending holds the payment, and one that fails lets it stand again", async () => {
  const f = books();
  assertEquals((await call(f, refundEvent("PAYMENT.REFUND.PENDING", refund("REF-1", "20.00", "PENDING")), pages([refund("REF-1", "20.00", "PENDING")]))).status, 200);
  assertEquals([f.kept(), f.rows[0].status], [["refund REF-1 open 2000 EUR"], "reversed"]);
  assertEquals((await call(f, refundEvent("PAYMENT.REFUND.FAILED", refund("REF-1", "20.00", "FAILED")), pages([refund("REF-1", "20.00", "FAILED")]))).status, 200);
  assertEquals([f.kept(), f.rows[0].status], [["refund REF-1 failed 2000 EUR"], "captured"]);
});

Deno.test("a reversed capture is kept as money taken back, with PayPal's own word", async () => {
  const f = books();
  assertEquals((await call(f, refundEvent("PAYMENT.CAPTURE.REVERSED", refund("REV-1", "100.00", "A_NEW_WORD")), pages([]))).status, 200);
  assertEquals([f.kept(), f.rows[0].status], [["refund REV-1 done 10000 EUR"], "reversed"]);
  assertEquals(f.rpcCalls.at(-1)?.args.p_reason, "PAYMENT.CAPTURE.REVERSED");
});

Deno.test("a dispute is lost only by the known word; any other end is ended, never won", async () => {
  for (const [code, state] of [["RESOLVED_BUYER_FAVOUR", "lost"], ["ANOTHER_WORD", "ended"]]) {
    const f = books();
    assertEquals((await call(f, { event_type: "CUSTOMER.DISPUTE.CREATED", resource: dispute("OPEN") }, pages([], [dispute("OPEN")]))).status, 200);
    assertEquals([f.kept(), f.rows[0].status], [["dispute PP-D-1 open 10000 EUR"], "reversed"]);
    await call(f, { event_type: "CUSTOMER.DISPUTE.RESOLVED", resource: dispute("RESOLVED", code) }, pages([], [dispute("RESOLVED", code)]));
    assertEquals([f.kept(), f.rows[0].status], [[`dispute PP-D-1 ${state} 10000 EUR`], "reversed"]);
  }
});

Deno.test("an account that may not read disputes: what the event itself says is kept", async () => {
  const f = books();
  assertEquals((await call(f, { event_type: "CUSTOMER.DISPUTE.CREATED", resource: dispute("OPEN") }, { ...pages([]), "/v1/customer/disputes": 403 })).status, 200);
  assertEquals(f.kept(), ["dispute PP-D-1 open 10000 EUR"]);
});

Deno.test("a dispute that names no capture of ours is left alone, without a question to PayPal", async () => {
  const f = books({ capture_id: "CAP-OTHER" });
  assertEquals(await call(f, { event_type: "CUSTOMER.DISPUTE.CREATED", resource: dispute("OPEN") }), { status: 200, asked: [], accounts: 0 });
  assertEquals(f.rpcCalls, []);
});

Deno.test("a refund before its payment is kept, and the payment is there too", async () => {
  const f = books(early);
  const related = { supplementary_data: { related_ids: { order_id: "O-1" } } };
  assertEquals((await call(f, refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00"), related), pages([refund("REF-1", "20.00")]))).status, 200);
  assertEquals([f.kept(), f.rows[0].status], [["refund REF-1 done 2000 EUR"], "created"]);
  const captured = { event_type: "PAYMENT.CAPTURE.COMPLETED", resource: { id: "CAP-1", status: "COMPLETED", amount: eur("100.00"), ...related } };
  assertEquals((await call(f, captured)).status, 200);
  assertEquals(f.rpcCalls.filter((c) => c.name === "settle_online_payment").length, 1);
  assertEquals([f.kept(), f.rows[0].status], [["refund REF-1 done 2000 EUR"], "reversed"]);
});

Deno.test("a refund of a capture nobody knows yet: the business whose webhook verifies it asks PayPal for the order", async () => {
  const f = books(early);
  const capture = { "/v2/payments/captures/CAP-1": { id: "CAP-1", supplementary_data: { related_ids: { order_id: "O-1" } } } };
  const event = refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00"));
  assertEquals((await call(f, event, { ...pages([refund("REF-1", "20.00")]), ...capture })).status, 200);
  assertEquals(f.kept(), ["refund REF-1 done 2000 EUR"]);
});

Deno.test("on a chosen date a refund asks PayPal nothing and keeps nothing, its payment known or not; in real time it is kept", async () => {
  const event = refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00")), answers = pages([refund("REF-1", "20.00")]);
  for (const over of [{}, early]) {
    const f = books(over, { chosenDate: ["ws-1", "ws-other"] });
    const { status, asked } = await call(f, event, answers);
    assertEquals([status, asked, f.kept()], [503, [], []]);
  }
  const real = books({}, { chosenDate: ["ws-other"] });
  assertEquals((await call(real, event, answers)).status, 200);
  assertEquals(real.kept(), ["refund REF-1 done 2000 EUR"]);
});

Deno.test("an account another business shares is asked, the payment of the one on a chosen date is left for later", async () => {
  const twin = { workspace_id: "ws-twin", config: CONFIG }, capture = { "/v2/payments/captures/CAP-1": { id: "CAP-1", supplementary_data: { related_ids: { order_id: "O-1" } } } };
  const f = books(early, { chosenDate: ["ws-1"], businesses: [OURS, twin] });
  const { status } = await call(f, refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00")), { ...pages([refund("REF-1", "20.00")]), ...capture });
  assertEquals([status, f.kept()], [503, []]);
});

Deno.test("a capture whose order PayPal does not name comes again; one of another order is left alone", async () => {
  const f = books(early);
  const event = refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00"));
  assertEquals((await call(f, event, { "/v2/payments/captures/CAP-1": { id: "CAP-1" } })).status, 503);
  assertEquals((await call(f, event, { "/v2/payments/captures/CAP-1": 500 })).status, 503);
  assertEquals((await call(f, event, { "/v2/payments/captures/CAP-1": { id: "CAP-1", supplementary_data: { related_ids: { order_id: "O-SHOP" } } } })).status, 200);
  assertEquals(f.rpcCalls, []);
});

Deno.test("a business never keeps a refund on another one's attempt", async () => {
  const f = books(early);
  const capture = { "/v2/payments/captures/CAP-1": { id: "CAP-1", supplementary_data: { related_ids: { order_id: "O-1" } } } };
  assertEquals((await call(f, refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00")), capture, "wh-other")).status, 200);
  assertEquals(f.rpcCalls, []);
});

Deno.test("a message nobody here verifies stays ok; while PayPal cannot verify it comes again", async () => {
  const f = books(early);
  const event = refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00"));
  assertEquals((await call(f, event, {}, "wh-nobody")).status, 200);
  // an account whose access PayPal refuses may be the one it is for
  assertEquals((await call(f, event, { "/v1/oauth2/token": 401 })).status, 503);
  assertEquals((await call(f, event, { "/v1/oauth2/token": 503 })).status, 500);
  assertEquals(f.rpcCalls, []);
});

Deno.test("a known payment: a message its business does not verify is refused, and a passing failure comes again", async () => {
  const f = books();
  const event = refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00"));
  assertEquals((await call(f, event, pages([]), "wh-other")).status, 400);
  assertEquals((await call(f, event, { ...pages([]), "/v2/checkout/orders/O-1": 503 })).status, 500);
  assertEquals(f.rpcCalls, []);
  const rest = books({}, { rpcErrors: { payment_adjustment_put_v1: "at rest" } });
  assertEquals((await call(rest, event, pages([]))).status, 500);
});

Deno.test("a sandbox event keeps nothing while test payments are off", async () => {
  const f = books({}, { credentials: { ...CONFIG, env: "sandbox" } });
  assertEquals((await call(f, refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00")), pages([]))).status, 200);
  assertEquals(f.rpcCalls, []);
});

Deno.test("a refund no payment is found for: a message without its signature parts is refused, and no account is read", async () => {
  const event = refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00"));
  const lacking = Object.keys(signed()).map((name) => Object.fromEntries(Object.entries(signed()).filter(([key]) => key !== name)));
  const certs = ["no address", "http://api.paypal.com/c", "https://paypal.com.example.org/c", "https://notpaypal.com/c", "https://api.paypal.com@example.org/c", "https://example.org/?u=https://api.paypal.com/"]
    .map((url) => signed({ "paypal-cert-url": url }));
  const times = ["yesterday", "2026-12-02T10:30:00Z", "2026-11-28T09:00:00Z"].map((time) => signed({ "paypal-transmission-time": time }));
  for (const headers of [...lacking, ...certs, ...times]) {
    assertEquals(await call(books(early), event, {}, "wh-1", { headers }), { status: 400, asked: [], accounts: 0 }, JSON.stringify(headers));
  }
  // what PayPal still delivers on its third day, and from a clock a little ahead
  for (const time of ["2026-11-29T09:00:00Z", "2026-12-02T10:02:00Z"]) {
    const { accounts } = await call(books(early), event, {}, "wh-1", { headers: signed({ "paypal-transmission-time": time }) });
    assertEquals(accounts > 0, true, time);
  }
});

Deno.test("a refund that names neither a payment nor a capture is left alone, and no account is read", async () => {
  const event = { event_type: "PAYMENT.CAPTURE.REFUNDED", resource: refund("REF-1", "20.00") };
  assertEquals(await call(books(early), event), { status: 200, asked: [], accounts: 0 });
});

Deno.test("accounts that take too long to ask: the message comes again, and a later delivery reaches the others", async () => {
  const slow = (n: number) => ({ workspace_id: `ws-${n}`, config: { client_id: `x${n}`, secret: "s", env: "live", webhook_id: `wh-${n + 10}` } });
  const event = refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00"));
  const capture = { "/v2/payments/captures/CAP-1": { id: "CAP-1", supplementary_data: { related_ids: { order_id: "O-1" } } } };
  const answers: number[] = [];
  for (let delivery = 0; delivery < 4; delivery++) {
    const f = books(early, { businesses: [slow(1), slow(2), slow(3), OURS] });
    let clock = NOW + delivery;
    const { status } = await call(f, event, { ...pages([refund("REF-1", "20.00")]), ...capture }, "wh-1", { now: () => clock, onAsk: () => (clock += 10_000) });
    assertEquals(f.kept().length, status === 200 ? 1 : 0);
    answers.push(status);
  }
  assertEquals([...new Set(answers)].sort(), [200, 503]);
});

Deno.test("a payment found is the one the message is about: another order or another capture is not it", async () => {
  const order = (order_id: string) => ({ supplementary_data: { related_ids: { order_id } } });
  const event = (over: Row, capture = "CAP-1") => refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00"),
    { links: [{ rel: "up", href: `https://api.paypal.com/v2/payments/captures/${capture}` }], ...over });
  const lists = pages([refund("REF-1", "20.00")]);
  // [the event, what PayPal answers of its capture]
  const others: Array<[Row, Record<string, Row>]> = [
    [event({ custom_id: INTENT, ...order("O-SHOP") }, "CAP-2"), {}],
    [event(order("O-SHOP")), {}],
    [event(order("O-1"), "CAP-2"), {}],
    [event({ custom_id: INTENT }, "CAP-2"), { "/v2/payments/captures/CAP-2": { id: "CAP-2", custom_id: INTENT, ...order("O-SHOP") } }],
    [event({}, "CAP-2"), { "/v2/payments/captures/CAP-2": { id: "CAP-2", ...order("O-1") } }],
  ];
  for (const [i, [one, capture]] of others.entries()) {
    const f = books();
    assertEquals([(await call(f, one, { ...lists, ...capture })).status, f.rpcCalls, f.rows[0].status], [200, [], "captured"], `case ${i}`);
  }
});

Deno.test("an attempt that waits for its order is found by its own name, and one that got its order meanwhile by that", async () => {
  const named = refundEvent("PAYMENT.CAPTURE.REFUNDED", refund("REF-1", "20.00"), { custom_id: INTENT, supplementary_data: { related_ids: { order_id: "O-1" } } });
  const waiting = books({ ...early, order_id: "pending:5743" });
  assertEquals([(await call(waiting, named)).status, waiting.rpcCalls], [503, []]);
  const late = books({ ...early, order_id: "pending:5743" }, { afterRead: (rows) => (rows[0].order_id = "O-1"), afterReadAt: 2 });
  assertEquals((await call(late, named, pages([refund("REF-1", "20.00")]))).status, 200);
  assertEquals(late.kept(), ["refund REF-1 done 2000 EUR"]);
});
