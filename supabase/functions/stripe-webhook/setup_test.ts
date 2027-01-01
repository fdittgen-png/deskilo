// SPDX-License-Identifier: AGPL-3.0-or-later
//
// While the signing secret or the key of Stripe is missing, a message of a
// payment, a refund, a dispute or a payout cannot be read: it is answered 503
// and Stripe sends it again. With both set again the same message is booked once.
import { assertEquals } from "jsr:@std/assert@1";
import { handle } from "./index.ts";
import { intentsFake } from "../_shared/testing/intents_fake.ts";

type Row = Record<string, unknown>;
type Business = { workspace_id: string; config: Row };
const SECRET = "whsec_ws1";
const ACCESS = { webhook_secret: SECRET, secret_key: "sk_live_1" };
const OTHER: Business = { workspace_id: "ws-other", config: { webhook_secret: "whsec_other", secret_key: "sk_live_other" } };
const NOW = 1_800_000_000;

/** The books with one payment of 100 of the business ws-1: captured, or with
 * [over] one that nobody told of yet. */
const books = (businesses: Business[], over: Row = {}) =>
  intentsFake({
    rows: [{ id: "i-1", provider: "stripe", order_id: "cs_1", capture_id: "pi_1", workspace_id: "ws-1", amount_cents: 10000, currency: "EUR", status: "captured", ...over }],
    credentials: businesses.find((b) => b.workspace_id === "ws-1")?.config ?? {},
    businesses,
  });
const early = { status: "created", capture_id: null };

const refund = { id: "re_1", object: "refund", payment_intent: "pi_1", amount: 2000, currency: "eur", status: "succeeded" };
const dispute = { id: "dp_1", object: "dispute", payment_intent: "pi_1", amount: 1200, currency: "eur", status: "needs_response" };
const message = (type: string, object: Row) => ({ type, livemode: true, created: NOW, data: { object } });
const paidEvent = message("checkout.session.completed", { id: "cs_1", payment_status: "paid", payment_intent: "pi_1", amount_total: 10000 });
const refundEvent = message("refund.created", refund);
const disputeEvent = message("charge.dispute.created", dispute);
const payoutEvent = message("payout.paid", { id: "po_1", amount: 9800, currency: "eur" });

/** One message of Stripe signed with [secret]. Stripe knows the payment, its
 * refund and its dispute, and answers for the key sk_live_1 alone; for any
 * other it answers [refusal], or with none that it holds no such payment.
 * [asked] receives the key of each question. */
async function send(f: ReturnType<typeof books>, event: Row, { refusal = 401, env = {}, asked = [], secret = SECRET }: { refusal?: number | null; env?: Record<string, string>; asked?: string[]; secret?: string } = {}) {
  const body = JSON.stringify(event);
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${NOW}.${body}`)));
  const signature = `t=${NOW},v1=${[...mac].map((b) => b.toString(16).padStart(2, "0")).join("")}`;
  const res = await handle(new Request("http://x/stripe-webhook", { method: "POST", body, headers: { "stripe-signature": signature } }), {
    admin: () => f.admin,
    env: (name) => env[name],
    nowS: () => NOW,
    fetch: ((input: string, init?: RequestInit) => {
      const key = new Headers(init?.headers).get("Authorization")!.replace("Bearer ", "");
      asked.push(key);
      const ours = key === "sk_live_1" || key === "sk_live_1_second";
      if (!ours && refusal) return Promise.resolve(new Response("", { status: refusal }));
      const path = new URL(input).pathname;
      const fee = { id: "txn_1", type: "charge", amount: 10000, fee: 200, net: 9800, currency: "eur" };
      if (path.startsWith("/v1/payment_intents/")) return Promise.resolve(Response.json({ id: "pi_1", latest_charge: { balance_transaction: fee } }));
      const lists: Record<string, Row[]> = { "/v1/checkout/sessions": [{ id: "cs_1" }], "/v1/refunds": [refund], "/v1/disputes": [dispute], "/v1/balance_transactions": [fee] };
      return Promise.resolve(Response.json({ data: ours ? lists[path] : [], has_more: false }));
    }) as typeof fetch,
  });
  return res.status;
}

/** What each of [events] is answered. */
async function answers(f: ReturnType<typeof books>, events: Row[], more: Parameters<typeof send>[2] = {}): Promise<number[]> {
  const all: number[] = [];
  for (const event of events) all.push(await send(f, event, more));
  return all;
}
const names = (f: ReturnType<typeof books>) => [...new Set(f.rpcCalls.map((c) => c.name))];

Deno.test("without an access a payment, a refund, a dispute and a payout come again; with it set again each is booked once", async () => {
  const ours: Business = { workspace_id: "ws-1", config: {} };
  const paying = books([ours], early), paidOut = books([ours]);
  const back = [refundEvent, disputeEvent, payoutEvent];
  assertEquals([await answers(paying, [paidEvent]), await answers(paidOut, back)], [[503], [503, 503, 503]]);
  assertEquals([paying.unread, paidOut.unread], [["ws-1 stripe"], ["ws-1 stripe"]], "the operator is told, once for three messages");
  ours.config.secret_key = ACCESS.secret_key;
  assertEquals([await answers(paying, [paidEvent]), await answers(paidOut, back)], [[503], [503, 503, 503]], "no signing secret");
  ours.config.webhook_secret = "whsec_changed";
  assertEquals([await answers(paying, [paidEvent]), await answers(paidOut, [refundEvent, disputeEvent])], [[400], [400, 400]], "another signing secret");
  assertEquals([paying.rpcCalls, paidOut.rpcCalls], [[], []]);

  Object.assign(ours.config, ACCESS);
  for (let twice = 0; twice < 2; twice++) assertEquals([await answers(paying, [paidEvent]), await answers(paidOut, back)], [[200], [200, 200, 200]]);
  assertEquals([paying.rows[0].status, names(paying)], ["captured", ["settle_online_payment", "record_provider_fee_v1"]]);
  assertEquals([paidOut.kept(), paidOut.rows[0].status], [["refund re_1 done 2000 EUR", "dispute dp_1 open 1200 EUR"], "reversed"]);
  const payouts = paidOut.rpcCalls.filter((c) => c.name === "record_provider_payout_v1").map((c) => c.args.p_payout_id);
  assertEquals([...new Set(payouts)], ["po_1"], "always the same number, which the database records once");
});

Deno.test("signed, but the key is missing or refused: the payment stands, its fee and all else come again", async () => {
  const ours: Business = { workspace_id: "ws-1", config: { webhook_secret: SECRET } };
  for (const [key, expected] of [[undefined, [503, 503, 503]], ["sk_live_8", [500, 500, 500]]] as const) {
    if (key) ours.config.secret_key = key;
    const paying = books([ours], early), paidOut = books([ours]);
    assertEquals(await send(paying, paidEvent), key ? 500 : 503);
    assertEquals([paying.rows[0].status, names(paying)], ["captured", ["settle_online_payment"]]);
    assertEquals(paying.unread, key ? [] : ["ws-1 stripe"], "a key Stripe refuses is no missing one");
    assertEquals([await answers(paidOut, [refundEvent, disputeEvent, payoutEvent]), paidOut.rpcCalls], [[...expected], []]);
  }
});

Deno.test("a known payment that the key does not find is of another account of Stripe: its refund comes again", async () => {
  const f = books([{ workspace_id: "ws-1", config: { webhook_secret: SECRET, secret_key: "sk_live_7" } }]);
  assertEquals([await send(f, refundEvent, { refusal: null }), f.rpcCalls], [503, []]);
});

Deno.test("another business is set up: the refund of a payment whose own business is not comes again", async () => {
  // the access of ws-1 was removed; the payment is known by its number
  const f = books([OTHER]);
  assertEquals([await send(f, refundEvent), f.rpcCalls, f.unread], [503, [], ["ws-1 stripe"]]);
  // it stands without its signing secret, so a message of any payment may be for it
  const half = books([OTHER, { workspace_id: "ws-1", config: { secret_key: "sk_live_1" } }], early);
  assertEquals([await answers(half, [refundEvent, payoutEvent]), half.rpcCalls], [[503, 503], []]);
});

Deno.test("everybody is set up and nobody's secret signed it: it is not for a business here and is acknowledged", async () => {
  const f = books([OTHER], early);
  assertEquals([await answers(f, [refundEvent, disputeEvent, payoutEvent]), f.rpcCalls], [[200, 200, 200], []]);
});

const INSTALLATION = { STRIPE_WEBHOOK_SECRET: "whsec_installation", STRIPE_SECRET_KEY: "sk_live_1" };

Deno.test("a secret and a key count together, from one source: half an access asks nobody and keeps nothing", async () => {
  // the payment is of ws-1, which stored nothing and uses the installation's access
  for (const half of [{ webhook_secret: SECRET }, { secret_key: "sk_live_1" }]) {
    for (const over of [{}, early]) {
      const f = books([{ workspace_id: "ws-half", config: half }], over);
      const asked: string[] = [];
      assertEquals(await answers(f, [refundEvent, disputeEvent, payoutEvent], { env: INSTALLATION, asked }), over === early || "webhook_secret" in half ? [503, 503, 503] : [400, 400, 503]);
      assertEquals([asked, f.rpcCalls, f.kept()], [[], [], []]);
    }
  }
  // its own secret or key is not completed by the installation's either way
  const own = books([{ workspace_id: "ws-1", config: { secret_key: "sk_live_7" } }]);
  assertEquals([await answers(own, [refundEvent, disputeEvent], { env: INSTALLATION, secret: "whsec_installation" }), own.kept()], [[503, 503], []]);
});

Deno.test("the installation's access as a whole serves a business that stored nothing", async () => {
  for (const businesses of [[], [OTHER], [{ workspace_id: "ws-1", config: {} }]]) {
    const f = books(businesses);
    assertEquals(await answers(f, [refundEvent, disputeEvent], { env: INSTALLATION, secret: "whsec_installation" }), [200, 200]);
    assertEquals(f.kept(), ["refund re_1 done 2000 EUR", "dispute dp_1 open 1200 EUR"]);
    // the installation's secret names no business, so a payout has nowhere to go
    assertEquals(await send(f, payoutEvent, { env: INSTALLATION, secret: "whsec_installation" }), 200);
  }
});

Deno.test("two businesses share one account of Stripe: the refund is kept on the payment of its own, whoever signed it", async () => {
  const twin = (over: Row): Business => ({ workspace_id: "ws-twin", config: { ...ACCESS, ...over } });
  const ours: Business = { workspace_id: "ws-1", config: ACCESS };
  // one secret and one key; a secret of its own each; a key of its own each
  for (const other of [twin({}), twin({ webhook_secret: "whsec_twin" }), twin({ secret_key: "sk_live_1_second" })]) {
    for (const businesses of [[ours, other], [other, ours]]) {
      const f = books(businesses);
      const secret = String(other.config.webhook_secret);
      assertEquals([await send(f, refundEvent, { secret }), f.kept()], [200, ["refund re_1 done 2000 EUR", "dispute dp_1 open 1200 EUR"]]);
    }
  }
});

Deno.test("a business that stored nothing shares the installation's account with another one: the refund is kept, whoever signed it", async () => {
  const sharer: Business = { workspace_id: "ws-sharer", config: ACCESS };
  const f = books([sharer, { workspace_id: "ws-1", config: {} }]);
  assertEquals([await answers(f, [refundEvent, disputeEvent], { env: INSTALLATION }), f.kept()], [[200, 200], ["refund re_1 done 2000 EUR", "dispute dp_1 open 1200 EUR"]]);
});

Deno.test("a payment is reported only by the access of its own business: another one keeps nothing on it", async () => {
  const signer: Business = { workspace_id: "ws-signer", config: ACCESS };
  const elsewhere = { webhook_secret: "whsec_2", secret_key: "sk_live_2" };
  // [what the payment's business stored, the installation's access, the answer]
  const cases: Array<[Row, Record<string, string>, number]> = [
    [elsewhere, {}, 400],
    [{ secret_key: "sk_live_2" }, {}, 503],
    [{ webhook_secret: "whsec_2" }, {}, 503],
    [{}, {}, 503],
    [{}, { STRIPE_WEBHOOK_SECRET: "whsec_installation", STRIPE_SECRET_KEY: "sk_live_9" }, 400],
  ];
  for (const [config, env, answer] of cases) {
    const f = books([signer, { workspace_id: "ws-1", config }]);
    assertEquals([await answers(f, [refundEvent, disputeEvent], { env }), f.rpcCalls, f.rows[0].status], [[answer, answer], [], "captured"], JSON.stringify([config, env]));
    assertEquals(f.unread, answer === 503 ? ["ws-1 stripe"] : [], "a message somebody else signed says nothing of a missing access");
  }
});

Deno.test("with every access whole a message that is not ours is acknowledged, whatever the installation has", async () => {
  for (const env of [{}, INSTALLATION]) {
    const f = books([OTHER, { workspace_id: "ws-1", config: ACCESS }], { order_id: "cs_else", capture_id: "pi_else" });
    assertEquals([await answers(f, [refundEvent, disputeEvent, payoutEvent], { env, secret: "whsec_nobody" }), f.rpcCalls], [[200, 200, 200], []]);
    assertEquals([await answers(f, [refundEvent, disputeEvent], { env }), f.rpcCalls], [[200, 200], []], "signed, of a session that is not ours");
  }
  const none = books([], { order_id: "cs_else", capture_id: "pi_else" });
  assertEquals(await answers(none, [refundEvent, payoutEvent], { env: INSTALLATION, secret: "whsec_nobody" }), [200, 200]);
});
