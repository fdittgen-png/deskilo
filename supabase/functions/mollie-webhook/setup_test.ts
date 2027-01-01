// SPDX-License-Identifier: AGPL-3.0-or-later
//
// While the key of Mollie is missing, a report of a payment or of a refund
// cannot be read: it is answered 503 and Mollie sends it again. With the key set
// again the same report books the payment and the refund once.
import { assertEquals } from "jsr:@std/assert@1";
import { handle } from "./index.ts";
import { intentsFake } from "../_shared/testing/intents_fake.ts";

type Row = Record<string, unknown>;
const KEY = "live_businesskey";
const eur = (value: string) => ({ value, currency: "EUR" });

/** The books with one payment of 100 at [provider] that nobody told of yet, and
 * the [stored] access, which a test changes. */
const books = (provider: string, stored: Row) =>
  intentsFake({
    rows: [{ id: "i-1", provider, order_id: "tr_1", workspace_id: "ws-1", amount_cents: 10000, currency: "EUR", reference: "PAY-1", status: "created" }],
    credentials: stored,
  });

/** One report of the payment, which names only its number. Mollie answers for
 * the right key alone; with [refunded] it knows a refund of 20. */
async function report(f: ReturnType<typeof books>, method: string | null, refunded = false) {
  let asked = 0;
  const res = await handle(
    new Request("http://x/mollie-webhook", { method: "POST", body: new URLSearchParams({ id: "tr_1" }) }),
    {
      admin: () => f.admin,
      env: () => undefined,
      allowTest: () => false,
      fetch: ((input: string, init?: RequestInit) => {
        asked++;
        if (new Headers(init?.headers).get("Authorization") !== `Bearer ${KEY}`) return Promise.resolve(new Response("", { status: 401 }));
        const path = new URL(input).pathname;
        if (path.endsWith("/chargebacks")) return Promise.resolve(Response.json({ _embedded: { chargebacks: [] } }));
        if (path.endsWith("/refunds")) {
          return Promise.resolve(Response.json({ _embedded: { refunds: refunded ? [{ id: "re_1", status: "refunded", amount: eur("20.00") }] : [] } }));
        }
        return Promise.resolve(Response.json({
          id: "tr_1", status: "paid", mode: "live", method, amount: eur("100.00"), metadata: { reference: "PAY-1" },
          ...(refunded ? { amountRefunded: eur("20.00") } : {}),
        }));
      }) as typeof fetch,
    },
  );
  return { status: res.status, text: await res.text(), asked };
}

for (const [provider, method] of [["mollie", null], ["wero", "wero"]] as const) {
  Deno.test(`${provider}: without a key a payment and a refund come again, and with the key set again each is booked once`, async () => {
    const stored: Row = {};
    const f = books(provider, stored);
    for (const refunded of [false, true]) {
      assertEquals(await report(f, method, refunded), { status: 503, text: "not_configured", asked: 0 });
    }
    assertEquals([f.rpcCalls, f.rows[0].status], [[], "created"]);
    assertEquals(f.unread, [`ws-1 ${provider}`], "the operator is told once");

    stored.api_key = "live_ofanotheraccount";
    assertEquals((await report(f, method)).status, 500, "a key Mollie refuses");
    assertEquals(f.rpcCalls, []);

    stored.api_key = KEY;
    assertEquals((await report(f, method)).status, 200);
    assertEquals([f.kept(), f.rows[0].status], [[], "captured"]);
    for (let twice = 0; twice < 2; twice++) assertEquals((await report(f, method, true)).status, 200);
    assertEquals([f.kept(), f.rows[0].status], [["refund re_1 done 2000 EUR"], "reversed"]);
    const settled = f.rpcCalls.filter((c) => c.name === "settle_online_payment").map((c) => `${c.args.p_order_id} ${c.args.p_capture_id}`);
    assertEquals([...new Set(settled)], ["tr_1 tr_1"], "always the same number, which the database credits once");
  });
}

Deno.test("a payment that is not ours is acknowledged, with a key or without", async () => {
  for (const stored of [{}, { api_key: KEY }]) {
    const f = books("mollie", stored);
    f.rows[0].order_id = "tr_other";
    assertEquals(await report(f, null), { status: 200, text: "ok", asked: 0 });
  }
});
