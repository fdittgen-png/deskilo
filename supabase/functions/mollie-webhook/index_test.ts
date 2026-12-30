// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3917 -- Mollie posts only a payment id. An intent whose provider answer
// was uncertain does not know it yet, so the webhook address names the
// intent; the payment is attached and settled on it only when Mollie, asked
// with the business's own key, shows that the payment carries that intent.
// The order request's own late write wins; a redelivery takes the
// known-payment path; an address naming nothing waiting, a payment carrying
// another intent, an unreachable Mollie or a failed read attaches nothing.
import { assertEquals } from "jsr:@std/assert@1";
import { handle, serve } from "./index.ts";
import { intentsFake } from "../_shared/testing/intents_fake.ts";

const INTENT = "00000000-0000-4000-8000-000000003917";
const KEY = "live_businesskey";

const waiting = (orderId = "pending:3917") => [{
  id: INTENT,
  provider: "mollie",
  order_id: orderId,
  workspace_id: "ws-1",
  amount_cents: 1250,
  currency: "EUR",
  reference: "PAY-2026-0001",
  status: "created",
}];

const fake = (opts: Partial<Parameters<typeof intentsFake>[0]> = {}) =>
  intentsFake({ rows: waiting(), credentials: { api_key: KEY }, ...opts });

const payment = (metadata: Record<string, unknown>) => ({
  id: "tr_late",
  status: "paid",
  mode: "live",
  amount: { value: "12.50", currency: "EUR" },
  metadata,
});
const carrying = () =>
  Promise.resolve(
    Response.json(
      payment({ reference: "PAY-2026-0001", deskilo_intent: INTENT }),
    ),
  );

async function call(
  f: ReturnType<typeof intentsFake>,
  query: string,
  answer: () => Promise<Response> = carrying,
) {
  const asked: Array<{ url: string; auth: string | null }> = [];
  const req = new Request(`http://x/mollie-webhook${query}`, {
    method: "POST",
    body: new URLSearchParams({ id: "tr_late" }),
    headers: { "content-type": "application/x-www-form-urlencoded" },
  });
  const res = await handle(req, {
    admin: () => f.admin,
    env: () => undefined,
    fetch: (input, init) => {
      asked.push({
        url: String(input),
        auth: new Headers(init?.headers).get("Authorization"),
      });
      return answer();
    },
    allowTest: () => false,
  });
  return { status: res.status, asked };
}

const settled = (f: ReturnType<typeof intentsFake>) =>
  f.rpcCalls.filter((c) => c.name === "settle_online_payment").map((
    c,
  ) => [c.args.p_provider, c.args.p_order_id]);

Deno.test("a payment whose intent waits for it: Mollie asked with the business's key, attached and settled on it", async () => {
  const f = fake();
  const { status, asked } = await call(f, `?intent=${INTENT}`);
  assertEquals(status, 200);
  // the payment, then its two lists, each with the business's own key
  assertEquals(asked.map((a) => a.url.replace(/^https:\/\/api\.mollie\.com\/v2\/payments\/|\?.*$/g, "")), ["tr_late", "tr_late/refunds", "tr_late/chargebacks"]);
  assertEquals(asked.every((a) => a.url.startsWith("https://api.mollie.com/") && a.auth === `Bearer ${KEY}`), true);
  assertEquals(f.rows[0].order_id, "tr_late");
  assertEquals(settled(f), [["mollie", "tr_late"]]);
});

Deno.test("the order request's late write before the attach: no row changed, settled on the stored payment", async () => {
  const f = fake({
    afterRead: (rows) => (rows[0].order_id = "tr_late"),
    afterReadAt: 2,
  });
  assertEquals((await call(f, `?intent=${INTENT}`)).status, 200);
  assertEquals(settled(f), [["mollie", "tr_late"]]);
});

Deno.test("a redelivery after the attach takes the known-payment path", async () => {
  const f = fake();
  await call(f, `?intent=${INTENT}`);
  assertEquals((await call(f, `?intent=${INTENT}`)).status, 200);
  assertEquals(
    settled(f),
    [["mollie", "tr_late"], ["mollie", "tr_late"]],
    "the database credits it once",
  );
});

Deno.test("an address naming nothing that waits settles nothing and answers 200", async () => {
  const f = fake({ rows: waiting("tr_other") });
  const { status, asked } = await call(f, `?intent=${INTENT}`);
  assertEquals(status, 200);
  assertEquals(asked, []);
  assertEquals(f.rows[0].order_id, "tr_other");
  assertEquals(f.rpcCalls, []);
});

Deno.test("a payment that does not carry the named intent attaches and settles nothing", async () => {
  const f = fake();
  const { status } = await call(
    f,
    `?intent=${INTENT}`,
    () =>
      Promise.resolve(Response.json(payment({ reference: "PAY-2026-0001" }))),
  );
  assertEquals(status, 200);
  assertEquals(f.rows[0].order_id, "pending:3917");
  assertEquals(f.rpcCalls, []);
});

Deno.test("on a chosen date Mollie is not asked, and sends its message again", async () => {
  const f = fake({ chosenDate: true });
  let asked = 0;
  const { status } = await call(f, `?intent=${INTENT}`, () => {
    asked++;
    return Promise.resolve(Response.json(payment({})));
  });
  assertEquals([status, asked, f.rpcCalls.length], [503, 0, 0]);
});

Deno.test("an unreachable Mollie changes nothing and is retried", async () => {
  const f = fake();
  const { status } = await call(
    f,
    `?intent=${INTENT}`,
    () => Promise.reject(new TypeError("connection reset")),
  );
  assertEquals(status, 500);
  assertEquals(f.rows[0].order_id, "pending:3917");
  assertEquals(f.rpcCalls, []);
});

Deno.test("a failed read of the intents is a 500, nothing written", async () => {
  const f = fake({ readError: true });
  assertEquals((await call(f, `?intent=${INTENT}`)).status, 500);
  assertEquals(f.rpcCalls, []);
});

// #4412 -- an uncaught error is the envelope: a code and the request id, never the error's own words.
Deno.test("#4412 mollie-webhook: a thrown error answers the envelope and no internal message", async () => {
  const saved = console.error;
  console.error = () => {};
  try {
    const answer = await serve({
      admin: () => {
        throw new Error("service role key sb_secret_xyz is wrong");
      },
      env: () => undefined,
      fetch: () => Promise.reject(new Error("unused")),
      allowTest: () => false,
    })(new Request("https://x.test/mollie-webhook", {
      method: "POST",
      headers: { "x-request-id": "r-hook", "content-type": "application/x-www-form-urlencoded" },
      body: "id=tr_abc123",
    }));
    assertEquals(answer.status, 500);
    const text = await answer.text();
    assertEquals(JSON.parse(text), { error: "internal_error", request_id: "r-hook" });
    assertEquals(/secret|sb_|wrong/i.test(text), false);
  } finally {
    console.error = saved;
  }
});

/** What the database says to every write of a business at rest. */
const atRest = "this business is at rest: nothing is lost, and nothing can be changed until it goes on";

Deno.test("a payment that comes in while the business is at rest is asked for again, and settled once it goes on", async () => {
  const refused = { settle_online_payment: atRest };
  const f = fake({ rows: waiting("tr_late"), rpcErrors: refused });
  assertEquals((await call(f, "")).status, 500, "Mollie sends it again");
  const awake = fake({ rows: waiting("tr_late") });
  assertEquals((await call(awake, "")).status, 200);
  assertEquals(settled(awake), [["mollie", "tr_late"]]);
});

Deno.test("a payment that failed while the business is at rest is asked for again too", async () => {
  const f = fake({ rows: waiting("tr_late"), rpcErrors: { mark_payment_failed: atRest } });
  const failed = () => Promise.resolve(Response.json({ ...payment({ deskilo_intent: INTENT }), status: "failed" }));
  assertEquals((await call(f, "", failed)).status, 500);
});

Deno.test("a business that has left: the notice is kept and accepted, nothing is attached, captured or booked here", async () => {
  const f = fake();
  const before = JSON.stringify(f.rows);
  const asked: Array<[string, Record<string, unknown>]> = [];
  f.admin.rpc = ((name: string, args: Record<string, unknown>) => {
    if (name !== "refuse_payment_provider_v1") asked.push([name, args]);
    return Promise.resolve({ data: true, error: null });
    // deno-lint-ignore no-explicit-any
  }) as any;
  assertEquals((await call(f, `?intent=${INTENT}`)).status, 200);
  assertEquals(asked.map(([name, args]) => [name, args.p_number, args.p_kind, args.p_intent]), [["payment_late_note_v1", "tr_late", "payment", INTENT]]);
  assertEquals(JSON.stringify(f.rows), before);
});

/** Mollie's answers for the payment: itself with its running totals, and its two
 * lists; a number is a status without a body. */
function lists(refunds: unknown[] | number, chargebacks: unknown[] | number, totals: Record<string, unknown> = {}) {
  const page = (name: string, of: unknown[] | number) => typeof of === "number" ? new Response("", { status: of }) : Response.json({ _embedded: { [name]: of }, _links: { next: null } });
  let asked = 0;
  // asked in this order on every report: the payment, its refunds, its chargebacks
  return () => Promise.resolve([
    () => Response.json({ ...payment({ reference: "PAY-2026-0001", deskilo_intent: INTENT }), ...totals }),
    () => page("refunds", refunds),
    () => page("chargebacks", chargebacks),
  ][asked++ % 3]());
}
const eur = (value: string) => ({ value, currency: "EUR" });
const refund = (id: string, value: string, status = "refunded") => ({ id, status, amount: eur(value), createdAt: "2026-12-01T10:00:00+00:00" });

Deno.test("a refund before its payment is kept, and the payment is there too", async () => {
  // Mollie tells of the refund first; the payment's own report never came
  const f = fake();
  assertEquals((await call(f, `?intent=${INTENT}`, lists([refund("re_1", "2.00")], [], { amountRefunded: eur("2.00") }))).status, 200);
  assertEquals(f.rpcCalls.map((c) => c.name), ["settle_online_payment", "payment_adjustment_put_v1"]);
  assertEquals([f.kept(), f.rows[0].status], [["refund re_1 done 200 EUR"], "reversed"]);
});

Deno.test("two refunds are two records, and the same report twice changes nothing", async () => {
  const f = fake({ rows: waiting("tr_late") });
  const both = lists([refund("re_2", "3.00"), refund("re_1", "2.00")], [], { amountRefunded: eur("5.00") });
  for (let i = 0; i < 2; i++) assertEquals((await call(f, "", both)).status, 200);
  assertEquals(f.kept(), ["refund re_2 done 300 EUR", "refund re_1 done 200 EUR"]);
});

Deno.test("a refund that fails afterwards: the payment stands again", async () => {
  const f = fake({ rows: waiting("tr_late") });
  await call(f, "", lists([refund("re_1", "2.00", "processing")], []));
  assertEquals(f.rows[0].status, "reversed");
  assertEquals((await call(f, "", lists([refund("re_1", "2.00", "failed")], []))).status, 200);
  assertEquals([f.kept(), f.rows[0].status], [["refund re_1 failed 200 EUR"], "captured"]);
});

Deno.test("a chargeback holds the payment until Mollie says that it was reversed: then it is won", async () => {
  const f = fake({ rows: waiting("tr_late") });
  const chargeback = { id: "chb_1", amount: eur("12.50"), createdAt: "2026-12-01T10:00:00+00:00" };
  await call(f, "", lists([], [chargeback], { amountChargedBack: eur("12.50") }));
  assertEquals([f.kept(), f.rows[0].status], [["dispute chb_1 open 1250 EUR"], "reversed"]);
  await call(f, "", lists([], [{ ...chargeback, reversedAt: "2026-12-09T10:00:00+00:00" }]));
  assertEquals([f.kept(), f.rows[0].status], [["dispute chb_1 won 1250 EUR"], "captured"]);
});

Deno.test("lists Mollie refuses for good: each running total is kept without a number", async () => {
  const f = fake({ rows: waiting("tr_late") });
  assertEquals((await call(f, "", lists(403, 403, { amountRefunded: eur("2.00"), amountChargedBack: eur("1.00") }))).status, 200);
  assertEquals([f.kept(), f.rows[0].status], [["dispute - open ?", "refund - done ?"], "reversed"]);
});

Deno.test("a list that cannot be read now: the payment is settled, and Mollie reports again", async () => {
  const f = fake({ rows: waiting("tr_late") });
  assertEquals((await call(f, "", lists(503, []))).status, 500);
  assertEquals([f.kept(), f.rows[0].status], [[], "captured"]);
  assertEquals((await call(f, "", lists([refund("re_1", "2.00")], []))).status, 200);
  assertEquals(f.kept(), ["refund re_1 done 200 EUR"]);
});

Deno.test("a record that is not kept is asked for again", async () => {
  const f = fake({ rows: waiting("tr_late"), rpcErrors: { payment_adjustment_put_v1: atRest } });
  assertEquals((await call(f, "", lists([refund("re_1", "2.00")], []))).status, 500);
});
