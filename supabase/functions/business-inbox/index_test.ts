// SPDX-License-Identifier: AGPL-3.0-or-later
//
// business-inbox carries a message into the database unchanged and the answer back; it reads no more than its limit and calls
// nothing a success that the database did not. Signatures and repeats are proved in the database (pgTAP 1489).
import { assertEquals } from "jsr:@std/assert@1";
import { handle, MAX_BODY_BYTES, serve, STATUS } from "./index.ts";

type Result = { data: unknown; error: { message: string } | null };

/** The database that answers [result] and remembers what it was asked. */
function database(result: Result) {
  const calls: { name: string; args: Record<string, unknown> }[] = [];
  // deno-lint-ignore no-explicit-any
  const admin = { rpc: (name: string, args: any) => (calls.push({ name, args }), Promise.resolve(result)) } as any;
  return { admin: () => admin, calls };
}

/** What the function answers to [body]. */
async function post(db: ReturnType<typeof database>, body: BodyInit | null, headers: Record<string, string> = {}, method = "POST") {
  const res = await handle(new Request("http://x/functions/v1/business-inbox", { method, body, headers }), db);
  return { status: res.status, body: await res.json() };
}

Deno.test("the raw bytes, the envelope and the own path reach the database, and nothing else", async () => {
  const db = database({ data: { outcome: "applied", answer: { side: "buyer" } }, error: null });
  const raw = '{"b": 1,  "a": "é"}';
  const res = await post(db, raw, { "x-deskilo-key": "claim:1", authorization: "Bearer someone", cookie: "c=1" });
  assertEquals(res, { status: 200, body: { outcome: "applied", answer: { side: "buyer" } } });
  assertEquals(db.calls[0].name, "business_inbox_accept");
  assertEquals(db.calls[0].args.p_path, "/business-inbox");
  assertEquals(db.calls[0].args.p_headers, { "x-deskilo-key": "claim:1" });
  const sent = Uint8Array.from(atob(db.calls[0].args.p_body_b64 as string), (c) => c.charCodeAt(0));
  assertEquals(sent, new TextEncoder().encode(raw));
});

Deno.test("each outcome has its status, and a refusal says nothing more than its word", async () => {
  for (const [outcome, status] of Object.entries(STATUS)) {
    const res = await post(database({ data: { outcome, answer: { secret: 1 } }, error: null }), "{}");
    assertEquals(res.status, status);
    assertEquals("answer" in res.body, status === 200 || outcome === "moved");
  }
});

Deno.test("what the database decides about an order is an answer, never an outage", async () => {
  for (const outcome of ["confirmed_already", "declined_already", "currency_differs"]) {
    const res = await post(database({ data: { outcome, answer: { currency: "EUR" } }, error: null }), "{}");
    assertEquals(res, { status: 200, body: { outcome, answer: { currency: "EUR" } } });
  }
  for (const outcome of ["too_many_lines", "order_refused", "terms_differ", "unknown_order", "order_differs"]) {
    const res = await post(database({ data: { outcome }, error: null }), "{}");
    assertEquals([res.status >= 400 && res.status < 500, res.body], [true, { outcome }]);
  }
});

Deno.test("an order that was not taken says why when its sender can act on it, and no other reason", async () => {
  const said = async (answer: unknown) => (await post(database({ data: { outcome: "order_refused", answer }, error: null }), "{}")).body;
  assertEquals(await said({ reason: "too_many_open", count: 200 }), { outcome: "order_refused", answer: { reason: "too_many_open" } });
  assertEquals(await said({ reason: "of the inside" }), { outcome: "order_refused" });
  assertEquals(await said(undefined), { outcome: "order_refused" });
  const other = await post(database({ data: { outcome: "too_many_lines", answer: { reason: "too_many_open" } }, error: null }), "{}");
  assertEquals(other.body, { outcome: "too_many_lines" });
});

Deno.test("an unknown outcome and a database that fails are a 500", async () => {
  assertEquals((await post(database({ data: { outcome: "maybe" }, error: null }), "{}")).status, 500);
  const failed = await post(database({ data: null, error: { message: "secret words" } }), "{}");
  assertEquals(failed, { status: 500, body: { outcome: "unavailable" } });
});

Deno.test("a body past the limit is given up while it arrives, whatever it declared", async () => {
  const db = database({ data: { outcome: "applied" }, error: null });
  let parts = 0;
  const endless = new ReadableStream<Uint8Array>({
    pull(controller) {
      parts++;
      controller.enqueue(new Uint8Array(65536));
    },
  });
  assertEquals((await post(db, endless)).status, 413);
  assertEquals(parts < 10, true);
  assertEquals((await post(db, "x".repeat(MAX_BODY_BYTES + 1))).status, 413);
  assertEquals((await post(db, "")).status, 400);
  assertEquals((await post(db, null, {}, "GET")).status, 405);
  assertEquals(db.calls.length, 0);
});

Deno.test("a thrown error answers the envelope and none of its words", async () => {
  const saved = console.error;
  console.error = () => {};
  try {
    const answer = await serve({ admin: () => { throw new Error("service role key sb_secret_xyz"); } })(
      new Request("https://x.test/functions/v1/business-inbox", { method: "POST", body: "{}", headers: { "x-request-id": "r-1" } }),
    );
    assertEquals([answer.status, await answer.json()], [500, { error: "internal_error", request_id: "r-1" }]);
  } finally {
    console.error = saved;
  }
});

Deno.test("a business at rest takes nothing for now: an answer after which the other server sends again", async () => {
  const res = await post(database({ data: { outcome: "at_rest" }, error: null }), "{}");
  assertEquals(res, { status: 503, body: { outcome: "at_rest" } });
});

Deno.test("a business that moved: come again later for a sender that does not know the word, the address for one that does", async () => {
  const answer = { address: "https://new.example.org" };
  const res = await post(database({ data: { outcome: "moved", answer }, error: null }), "{}");
  // 5xx is what a sender of any version takes for "later", exactly as for a business at rest
  assertEquals(res, { status: 503, body: { outcome: "moved", answer } });
});
