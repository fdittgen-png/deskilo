// SPDX-License-Identifier: AGPL-3.0-or-later
//
// While the access to PayPal is missing, a message of a payment, a refund or a
// dispute cannot be read: it is answered 503 and PayPal sends it again. With the
// access set again the same message is booked once.
import { assertEquals } from "jsr:@std/assert@1";
import { handle } from "./index.ts";
import { intentsFake } from "../_shared/testing/intents_fake.ts";

type Row = Record<string, unknown>;
type Business = { workspace_id: string; config: Row };
const ACCESS = { client_id: "c", secret: "s", env: "live", webhook_id: "wh-1" };
const NOW = Date.parse("2026-12-02T10:00:00Z");
const eur = (value: string) => ({ value, currency_code: "EUR" });

/** The books with one payment of 100 of [businesses]' first one: captured, or
 * with [over] one that nobody told of yet. */
const books = (businesses: Business[], over: Row = {}) =>
  intentsFake({
    rows: [{ id: "i-1", provider: "paypal", order_id: "O-1", capture_id: "CAP-1", workspace_id: "ws-1", amount_cents: 10000, currency: "EUR", reference: "PAY-1", status: "captured", ...over }],
    credentials: businesses[0]?.config ?? {},
    businesses,
  });
const early = { status: "created", capture_id: null };

const refund = { id: "REF-1", status: "COMPLETED", amount: eur("20.00") };
const dispute = { dispute_id: "PP-D-1", status: "OPEN", dispute_amount: eur("80.00"), disputed_transactions: [{ seller_transaction_id: "CAP-1" }] };
const order = { supplementary_data: { related_ids: { order_id: "O-1" } } };
const paidEvent = { event_type: "PAYMENT.CAPTURE.COMPLETED", resource: { id: "CAP-1", status: "COMPLETED", amount: eur("100.00"), ...order } };
const refundEvent = { event_type: "PAYMENT.CAPTURE.REFUNDED", resource: { ...refund, links: [{ rel: "up", href: "https://api.paypal.com/v2/payments/captures/CAP-1" }] } };
const disputeEvent = { event_type: "CUSTOMER.DISPUTE.CREATED", resource: dispute };

/** One message of PayPal, sent for the webhook wh-1 of the account c / s, which
 * knows [refunds] and [disputes] of the payment. */
async function send(f: ReturnType<typeof books>, event: unknown, refunds: Row[] = [], disputes: Row[] = [], env: Record<string, string> = {}) {
  const pages: Record<string, Row> = {
    "/v1/oauth2/token": { access_token: "t" },
    "/v2/payments/captures/CAP-1": { id: "CAP-1", ...order },
    "/v2/checkout/orders/O-1": { id: "O-1", purchase_units: [{ payments: { captures: [{ id: "CAP-1" }], refunds } }] },
    "/v1/customer/disputes": { items: disputes.map((d) => ({ dispute_id: d.dispute_id })) },
    "/v1/customer/disputes/PP-D-1": dispute,
  };
  const res = await handle(
    new Request("http://x/paypal-webhook", {
      method: "POST",
      body: JSON.stringify(event),
      headers: {
        "paypal-transmission-id": "tr-1", "paypal-transmission-time": "2026-12-02T09:59:00Z", "paypal-transmission-sig": "sig",
        "paypal-cert-url": "https://api.paypal.com/v1/notifications/certs/CERT-1", "paypal-auth-algo": "SHA256withRSA",
      },
    }),
    {
      admin: () => f.admin,
      env: (name) => env[name],
      allowTest: () => false,
      now: () => NOW,
      fetch: ((input: string, init?: RequestInit) => {
        const path = new URL(input).pathname;
        if (path === "/v1/oauth2/token" && new Headers(init?.headers).get("Authorization") !== `Basic ${btoa("c:s")}`) {
          return Promise.resolve(new Response("", { status: 401 }));
        }
        if (path.endsWith("/verify-webhook-signature")) {
          return Promise.resolve(Response.json({ verification_status: JSON.parse(String(init?.body)).webhook_id === "wh-1" ? "SUCCESS" : "FAILURE" }));
        }
        return Promise.resolve(path in pages ? Response.json(pages[path]) : new Response("", { status: 404 }));
      }) as typeof fetch,
    },
  );
  return `${res.status} ${await res.text()}`;
}

Deno.test("without an access a payment, a refund and a dispute come again; with it set again each is booked once", async () => {
  const ours: Business = { workspace_id: "ws-1", config: {} };
  const paying = books([ours], early), paidOut = books([ours]);
  const all = async () => [await send(paying, paidEvent), await send(paidOut, refundEvent, [refund]), await send(paidOut, disputeEvent, [refund], [dispute])];
  assertEquals(await all(), ["503 not_configured", "503 not_configured", "503 not_configured"]);
  assertEquals([paying.unread, paidOut.unread], [["ws-1 paypal"], ["ws-1 paypal"]], "the operator is told, once for three messages");
  // each part of it is needed
  for (const part of ["client_id", "secret", "webhook_id"]) {
    Object.assign(ours.config, ACCESS);
    delete ours.config[part];
    assertEquals(await all(), ["503 not_configured", "503 not_configured", "503 not_configured"], part);
  }
  Object.assign(ours.config, ACCESS, { secret: "changed" });
  assertEquals(await all(), ["500 verification_error", "500 verification_error", "500 verification_error"]);
  Object.assign(ours.config, ACCESS, { webhook_id: "wh-of-another" });
  assertEquals(await all(), ["400 verification_failed", "400 verification_failed", "400 verification_failed"]);
  assertEquals([paying.rpcCalls, paidOut.rpcCalls], [[], []]);

  Object.assign(ours.config, ACCESS);
  for (let twice = 0; twice < 2; twice++) assertEquals(await all(), ["200 ok", "200 ok", "200 ok"]);
  assertEquals(paying.rows[0].status, "captured");
  assertEquals(new Set(paying.rpcCalls.map((c) => `${c.name} ${c.args.p_order_id} ${c.args.p_capture_id}`)).size, 1, "always the same number, which the database credits once");
  assertEquals([paidOut.kept(), paidOut.rows[0].status], [["refund REF-1 done 2000 EUR", "dispute PP-D-1 open 8000 EUR"], "reversed"]);
});

Deno.test("a refund of a payment nobody told of yet comes again while an account cannot be asked, and is kept once afterwards", async () => {
  const other: Business = { workspace_id: "ws-other", config: { client_id: "c", secret: "s", env: "live", webhook_id: "wh-other" } };
  // no business has an access, one of two has none, one of two holds a secret that was changed
  for (const without of [[], [other, { workspace_id: "ws-1", config: { env: "live" } }], [other, { workspace_id: "ws-1", config: { ...ACCESS, secret: "changed" } }]]) {
    const f = books(without, early);
    assertEquals(await send(f, refundEvent, [refund]), "503 not_configured", JSON.stringify(without));
    assertEquals(f.rpcCalls, []);
  }
  const f = books([{ workspace_id: "ws-1", config: ACCESS }, other], early);
  for (let twice = 0; twice < 2; twice++) assertEquals(await send(f, refundEvent, [refund]), "200 ok");
  assertEquals(f.kept(), ["refund REF-1 done 2000 EUR"]);
});

Deno.test("a payment is reported only by the account of its own business: another one keeps nothing on it", async () => {
  // the payment is of ws-1, which stored nothing and uses the installation's account
  const installation = { PAYPAL_CLIENT_ID: "c", PAYPAL_SECRET: "s", PAYPAL_ENV: "live", PAYPAL_WEBHOOK_ID: "wh-installation" };
  for (const config of [{ webhook_id: "wh-1" }, ACCESS]) {
    const other: Business = { workspace_id: "ws-other", config };
    for (const [over, answer] of [[early, "200 ok"], [{}, "400 verification_failed"]] as const) {
      const f = intentsFake({ rows: books([], over).rows, credentials: {}, businesses: [other] });
      assertEquals([await send(f, refundEvent, [refund], [], installation), f.rpcCalls], [answer, []]);
    }
  }
});

Deno.test("what does not concern a business here is acknowledged without an access too", async () => {
  const f = books([], { order_id: "O-OTHER", capture_id: "CAP-OTHER" });
  assertEquals([await send(f, paidEvent), await send(f, disputeEvent)], ["200 ok", "200 ok"]);
  assertEquals(await send(f, { ...refundEvent, resource: { ...refundEvent.resource, ...order } }), "200 ok", "a refund that names an order of others");
});
