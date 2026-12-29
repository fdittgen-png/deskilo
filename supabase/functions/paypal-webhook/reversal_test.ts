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

/** PayPal as it answers: [pages] by path, a number is a status without a body.
 * It verifies a message for the webhook [verifies]. */
async function call(f: ReturnType<typeof books>, event: unknown, pages: Record<string, Row | number> = {}, verifies = "wh-1") {
  const asked: string[] = [];
  const res = await handle(new Request("http://x/paypal-webhook", { method: "POST", body: JSON.stringify(event) }), {
    admin: () => f.admin,
    env: () => undefined,
    allowTest: () => false,
    fetch: ((input: string, init?: RequestInit) => {
      const path = new URL(input).pathname;
      asked.push(path);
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
  return { status: res.status, asked };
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
  assertEquals(await call(f, { event_type: "CUSTOMER.DISPUTE.CREATED", resource: dispute("OPEN") }), { status: 200, asked: [] });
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
  assertEquals((await call(f, event, { "/v1/oauth2/token": 401 })).status, 200);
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
