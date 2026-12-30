// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refund or a dispute at Stripe is kept on its online payment by Stripe's own
// number: the checkout session is found from the payment intent with the key of
// the workspace whose own secret signed the event, and the refunds and disputes
// are read from Stripe's lists. A charge of no session of ours, an event no
// workspace signed and a test-mode event record nothing and are acknowledged; a
// passing failure asks for a redelivery.
import { assertEquals } from "jsr:@std/assert@1";
import { handle } from "./index.ts";
import { handleReversal, ignoresTestEvent, isReversalEvent } from "./reversal.ts";
import { intentsFake } from "../_shared/testing/intents_fake.ts";

type Row = Record<string, unknown>;

const SECRET = "whsec_ws1";
const OURS = { workspace_id: "ws-1", config: { webhook_secret: SECRET, secret_key: "sk_live_1" } };
const OTHER = { workspace_id: "ws-other", config: { webhook_secret: "whsec_other", secret_key: "sk_live_other" } };

/** The books with one payment of 100, captured unless [status] says other. */
const books = (opts: { status?: string; order?: string; businesses?: Row[]; rpcErrors?: Record<string, string>; chosenDate?: string[] } = {}) =>
  intentsFake({
    rows: [{ id: "i-1", provider: "stripe", order_id: opts.order ?? "cs_1", workspace_id: "ws-1", status: opts.status ?? "captured" }],
    credentials: OURS.config,
    businesses: opts.businesses ?? [OTHER, OURS],
    rpcErrors: opts.rpcErrors,
    chosenDate: opts.chosenDate,
  });

/** Stripe as it answers: each list by its path, a number is a status without a
 * body. `asked` holds each path with the key it was asked with. */
function stripe(lists: { sessions?: Row[] | number; refunds?: Row[] | number; disputes?: Row[] | number } = {}, refuses: string[] = []) {
  const asked: string[] = [];
  const fetchFn = ((input: string, init?: RequestInit) => {
    const path = new URL(input).pathname;
    const key = new Headers(init?.headers).get("authorization")?.replace("Bearer ", "") ?? "";
    asked.push(`${path} ${key}`);
    if (refuses.includes(key)) return Promise.resolve(new Response("", { status: 403 }));
    const answer = path.endsWith("/sessions")
      ? lists.sessions ?? [{ id: "cs_1" }]
      : path.endsWith("/refunds")
      ? lists.refunds ?? []
      : path.endsWith("/disputes")
      ? lists.disputes ?? []
      : [];
    return Promise.resolve(typeof answer === "number" ? new Response("", { status: answer }) : Response.json({ data: answer }));
  }) as unknown as typeof fetch;
  return { fetchFn, asked };
}

const refund = (id: string, amount: number, status = "succeeded") => ({ id, object: "refund", payment_intent: "pi_1", amount, currency: "eur", status, created: 1767225600 });
const dispute = (status = "needs_response", over: Row = {}) => ({ id: "dp_1", object: "dispute", charge: "ch_1", payment_intent: "pi_1", amount: 1200, currency: "eur", status, ...over });
const charge = { id: "ch_1", object: "charge", payment_intent: "pi_1", amount_refunded: 500, currency: "eur" };
const event = (type: string, object: Row, over: Row = {}) => ({ type, livemode: true, data: { object }, ...over });
const opened = (over: Row = {}) => event("charge.dispute.created", dispute(), over);

/** One report of Stripe, signed with [secret]. */
const run = async (f: ReturnType<typeof books>, e: Row, s = stripe(), secret = SECRET, env: Record<string, string> = {}) =>
  (await handleReversal(e, (one) => Promise.resolve(one === secret), { admin: () => f.admin, env: (n) => env[n], fetch: s.fetchFn })).status;

Deno.test("the events of refunds and disputes that are handled", () => {
  for (const t of ["refund.created", "refund.updated", "refund.failed", "charge.refunded"]) assertEquals(isReversalEvent(t), true, t);
  for (const t of ["created", "updated", "closed", "funds_withdrawn", "funds_reinstated"]) assertEquals(isReversalEvent(`charge.dispute.${t}`), true, t);
  for (const t of ["charge.succeeded", "checkout.session.completed", "payout.paid", undefined]) assertEquals(isReversalEvent(t), false);
});

Deno.test("on a chosen date a refund asks Stripe nothing and keeps nothing, and comes again; back in real time it is kept", async () => {
  const dated = books({ chosenDate: ["ws-1"] }), s = stripe({ refunds: [refund("re_1", 2000)] });
  assertEquals(await run(dated, event("charge.refunded", charge), s), 503);
  assertEquals([s.asked, dated.kept()], [[], []]);
  const real = books({ chosenDate: ["ws-other"] });
  assertEquals(await run(real, event("charge.refunded", charge), s), 200);
  assertEquals(real.kept(), ["refund re_1 done 2000 EUR"]);
});

Deno.test("two businesses share an account: the key of the one in real time never reads the lists of the one on a chosen date", async () => {
  const twin = { workspace_id: "ws-twin", config: { webhook_secret: SECRET, secret_key: "sk_live_1" } };
  const f = books({ chosenDate: ["ws-1"], businesses: [OURS, twin] }), s = stripe({ refunds: [refund("re_1", 2000)] });
  assertEquals(await run(f, event("charge.refunded", charge), s), 503);
  assertEquals([s.asked, f.kept()], [["/v1/checkout/sessions sk_live_1"], []]);
});

Deno.test("20 and 30 are two refunds, also for a webhook that sends only charge.refunded, and twice changes nothing", async () => {
  const f = books();
  assertEquals(await run(f, event("charge.refunded", charge), stripe({ refunds: [refund("re_1", 2000)] })), 200);
  const both = stripe({ refunds: [refund("re_2", 3000), refund("re_1", 2000)] });
  for (let i = 0; i < 2; i++) assertEquals(await run(f, event("charge.refunded", charge), both), 200);
  assertEquals(f.kept(), ["refund re_1 done 2000 EUR", "refund re_2 done 3000 EUR"]);
  assertEquals(f.rows[0].status, "reversed");
  assertEquals(both.asked.slice(0, 3), ["/v1/checkout/sessions sk_live_1", "/v1/refunds sk_live_1", "/v1/disputes sk_live_1"]);
});

Deno.test("a refund that fails afterwards: the payment stands again", async () => {
  const f = books();
  await run(f, event("refund.created", refund("re_1", 2000, "pending")), stripe({ refunds: [refund("re_1", 2000, "pending")] }));
  assertEquals([f.kept(), f.rows[0].status], [["refund re_1 open 2000 EUR"], "reversed"]);
  assertEquals(await run(f, event("refund.failed", refund("re_1", 2000, "failed")), stripe({ refunds: [refund("re_1", 2000, "failed")] })), 200);
  assertEquals([f.kept(), f.rows[0].status], [["refund re_1 failed 2000 EUR"], "captured"]);
});

Deno.test("a dispute that is won gives the payment back, one that is lost does not; its fee is kept once", async () => {
  const fee = { balance_transactions: [{ id: "txn_1", fee: 1500, currency: "eur" }] };
  for (const [state, payment] of [["won", "captured"], ["lost", "reversed"]]) {
    const f = books();
    assertEquals(await run(f, opened(), stripe({ disputes: [dispute()] })), 200);
    assertEquals(f.rows[0].status, "reversed");
    const s = stripe({ disputes: [dispute(state, fee)] });
    for (const type of ["charge.dispute.funds_withdrawn", "charge.dispute.closed"]) assertEquals(await run(f, event(type, dispute(state, fee)), s), 200);
    assertEquals([f.kept(), f.rows[0].status], [[`dispute dp_1 ${state} 1200 EUR`, "fee txn_1 done 1500 EUR"], payment]);
  }
});

Deno.test("a refund before its payment is kept, and the payment is there too", async () => {
  const f = books({ status: "created" });
  assertEquals(await run(f, event("refund.created", refund("re_1", 2000)), stripe({ refunds: [refund("re_1", 2000)] })), 200);
  assertEquals([f.kept(), f.rows[0].status], [["refund re_1 done 2000 EUR"], "created"]);
  const body = JSON.stringify(event("checkout.session.completed", { id: "cs_1", payment_status: "paid", payment_intent: "pi_1", amount_total: 10000 }));
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(SECRET), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`1000.${body}`)));
  const signature = `t=1000,v1=${[...mac].map((b) => b.toString(16).padStart(2, "0")).join("")}`;
  const paid = await handle(new Request("http://x", { method: "POST", body, headers: { "stripe-signature": signature } }),
    { admin: () => f.admin, env: () => undefined, nowS: () => 1000, fetch: stripe().fetchFn });
  assertEquals(paid.status, 200);
  assertEquals(f.rpcCalls.filter((c) => c.name === "settle_online_payment").map((c) => c.args.p_amount_cents), [10000]);
  assertEquals([f.kept(), f.rows[0].status], [["refund re_1 done 2000 EUR"], "reversed"]);
});

Deno.test("lists Stripe refuses for good: what the event itself says is kept", async () => {
  const refused = () => stripe({ refunds: 403, disputes: 403 });
  const f = books();
  assertEquals(await run(f, event("refund.created", refund("re_1", 2000)), refused()), 200);
  assertEquals(await run(f, opened(), refused()), 200);
  assertEquals(f.kept(), ["refund re_1 done 2000 EUR", "dispute dp_1 open 1200 EUR"]);
  // a charge names only a sum: one record, its amount not reported
  const g = books();
  assertEquals(await run(g, event("charge.refunded", charge), refused()), 200);
  assertEquals([g.kept(), g.rows[0].status], [["refund - done ?"], "reversed"]);
  assertEquals(g.rpcCalls.map((c) => c.args.p_reason), ["charge.refunded 5.00 EUR"]);
});

Deno.test("no read of Stripe waits without end: the session's has the time limit of the lists'", async () => {
  const s = stripe({ sessions: [{ id: "cs_1" }], disputes: [dispute()] });
  const without: string[] = [];
  const watched = ((input: string, init?: RequestInit) => {
    if (!(init?.signal instanceof AbortSignal)) without.push(new URL(input).pathname);
    return s.fetchFn(input, init);
  }) as unknown as typeof fetch;
  assertEquals(await run(books(), opened(), { ...s, fetchFn: watched }), 200);
  assertEquals(s.asked.length, 3);
  assertEquals(without, []);
});

Deno.test("a passing failure asks for a redelivery and keeps nothing", async () => {
  for (const s of [stripe({ refunds: 503 }), stripe({ disputes: 429 }), stripe({ sessions: 503 })]) {
    const f = books();
    assertEquals(await run(f, opened(), s), 500);
    assertEquals(f.rpcCalls, []);
  }
  assertEquals(await run(books({ rpcErrors: { payment_adjustment_put_v1: "at rest" } }), opened(), stripe({ disputes: [dispute()] })), 500);
});

Deno.test("a session whose attempt does not know it yet asks for a redelivery; an attempt of another installation does not", async () => {
  const id = "00000000-0000-4000-8000-000000005743";
  const f = books({ order: "pending:5743" });
  const named = stripe({ sessions: [{ id: "cs_1", metadata: { deskilo_intent: id } }] });
  assertEquals(await run(f, opened(), named), 200);
  f.rows[0].id = id;
  assertEquals(await run(f, opened(), named), 503);
  // an attempt that knows its session already is not this session's
  f.rows[0].order_id = "cs_other";
  assertEquals(await run(f, opened(), named), 200);
  assertEquals(f.kept(), []);
});

Deno.test("nothing of ours: no session, no known session, no workspace signed it, or a test-mode event", async () => {
  const f = books();
  assertEquals(await run(f, opened(), stripe({ sessions: [] })), 200);
  assertEquals(await run(f, opened(), stripe({ sessions: [{ id: "cs_unknown" }] })), 200);
  assertEquals(await run(f, opened(), stripe(), "whsec_nobody"), 200);
  assertEquals(await run(f, opened({ livemode: false })), 200);
  assertEquals(f.rpcCalls, []);
});

Deno.test("a key Stripe refuses asks for a redelivery, never a lost reversal", async () => {
  const f = books();
  assertEquals(await run(f, opened(), stripe({ sessions: 401 })), 500);
  assertEquals(f.rpcCalls, []);
});

Deno.test("two workspaces share the signing secret: the one whose key finds the session also reads its lists", async () => {
  const f = books({ businesses: [
    { workspace_id: "ws-a", config: { webhook_secret: SECRET, secret_key: "sk_live_a" } },
    { workspace_id: "ws-1", config: { webhook_secret: SECRET, secret_key: "sk_live_b" } },
  ] });
  const s = stripe({ disputes: [dispute()] }, ["sk_live_a"]);
  assertEquals(await run(f, opened(), s), 200);
  assertEquals(f.kept(), ["dispute dp_1 open 1200 EUR"]);
  assertEquals(s.asked.at(-1), "/v1/disputes sk_live_b");
});

Deno.test("an installation on the environment's secret and key keeps the dispute", async () => {
  const f = books({ businesses: [] });
  const env = { STRIPE_WEBHOOK_SECRET: "whsec_env", STRIPE_SECRET_KEY: "sk_live_env" };
  assertEquals(await run(f, opened(), stripe(), "whsec_env", env), 200);
  assertEquals(f.kept(), ["dispute dp_1 open 1200 EUR"]);
});

Deno.test("with test payments on, a test-mode dispute is kept", async () => {
  const f = books();
  assertEquals(await run(f, opened({ livemode: false }), stripe(), SECRET, { DESKILO_ALLOW_TEST_PAYMENTS: "true" }), 200);
  assertEquals(f.kept().length, 1);
});

Deno.test("a test-mode event is ignored only while test payments are off", () => {
  assertEquals(ignoresTestEvent({ livemode: false }, () => undefined), true);
  assertEquals(ignoresTestEvent({ livemode: false }, (n) => n === "DESKILO_ALLOW_TEST_PAYMENTS" ? "true" : undefined), false);
  assertEquals(ignoresTestEvent({ livemode: true }, () => undefined), false);
});
