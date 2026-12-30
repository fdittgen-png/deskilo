// SPDX-License-Identifier: AGPL-3.0-or-later
//
// business-outbox: who may start it, that a message goes out byte for byte, that a silent server holds up nobody else, that
// whatever goes wrong on the way is an answer that is missing and never a success, and what a person reads who opens an
// invitation or agrees to one. When a message is due and what an answer means is proved in the database (pgTAP 1489).
import { assertEquals } from "jsr:@std/assert@1";
import { safeFetch } from "../_shared/safe_fetch.ts";
import { type Db, handle, OUTBOX_SECRET_HEADER, RUN_BUDGET_MS, send } from "./index.ts";

type Row = Record<string, unknown>;
const SECRET = "outbox-secret-for-tests";
const SERVICE = "service-credential-for-tests";
const B = "https://b.example.org";

/** One waiting message for [origin]. */
const message = (id: string, origin = B): Row => ({
  event_id: id,
  lease_token: `lease-${id}`,
  origin,
  url: `${origin}/functions/v1/business-inbox`,
  headers: { "x-deskilo-event": id },
  body: `{"id":  "${id}", "a": "é"}`,
});

/** What the database books for an answer when a test does not say. */
const byOutcome = (r: Row): Row => ({ state: r.outcome === "applied" ? "delivered" : "pending", outcome: r.outcome });

/** The database: hands out [waiting], at most two at a time for one server, and remembers the answers. */
function outbox(waiting: Row[], booked = byOutcome) {
  const left = [...waiting];
  const underWay: Row[] = [];
  const answers: Record<string, Row> = {};
  const db: Db = {
    rpc: (fn, args) => {
      if (fn === "business_outbox_take") {
        const i = left.findIndex((m) =>
          (args.p_event_id === null || m.event_id === args.p_event_id) && underWay.filter((u) => u.origin === m.origin).length < 2
        );
        if (i < 0) return Promise.resolve({ data: null, error: null });
        const [one] = left.splice(i, 1);
        underWay.push(one);
        return Promise.resolve({ data: one, error: null });
      }
      const at = underWay.findIndex((u) => u.event_id === args.p_event_id && u.lease_token === args.p_lease_token);
      assertEquals(at >= 0, true, "an answer is booked with the lease of its message");
      underWay.splice(at, 1);
      answers[String(args.p_event_id)] = args.p_result as Row;
      return Promise.resolve({ data: booked(args.p_result as Row), error: null });
    },
  };
  return { db, answers };
}

/** The function on [db], as the person [person] sees the database, with the other servers [fetcher]. */
function deps(db: Db, fetcher: (url: string, init: RequestInit) => Promise<Response>, person?: Db) {
  return {
    service: () => db,
    person: () => person ?? db,
    env: (name: string) => ({ BUSINESS_OUTBOX_SECRET: SECRET, SUPABASE_SERVICE_ROLE_KEY: SERVICE })[name],
    fetch: ((input: string, init: RequestInit) => fetcher(input, init)) as typeof fetch,
    now: () => Date.now(),
  };
}

/** A database that answers one question of a person. */
const personDb = (data: unknown, error: { code?: string; message?: string } | null = null): Db => ({
  rpc: () => Promise.resolve({ data, error }),
});

const applied = () => Promise.resolve(Response.json({ outcome: "applied" }));
const post = (body: unknown, headers: Record<string, string>) =>
  new Request("https://x.test/functions/v1/business-outbox", { method: "POST", body: JSON.stringify(body), headers });
const asJob = { [OUTBOX_SECRET_HEADER]: SECRET, authorization: "Bearer anon" };
const asPerson = { authorization: "Bearer person" };

Deno.test("only the job's secret or the service credential sends what is due", async () => {
  const box = outbox([message("1")]);
  const d = deps(box.db, applied);
  assertEquals((await handle(post({}, {}), d)).status, 401);
  assertEquals((await handle(post({}, { ...asPerson, [OUTBOX_SECRET_HEADER]: "guess" }), d)).status, 400);
  assertEquals(box.answers, {});
  assertEquals(await (await handle(post({}, asJob), d)).json(), { sent: { delivered: 1 }, failures: 0 });
  assertEquals((await handle(post({}, { authorization: `Bearer ${SERVICE}` }), d)).status, 200);
});

Deno.test("a message goes out byte for byte with its signed headers", async () => {
  const seen: unknown[] = [];
  const box = outbox([message("1")]);
  await handle(post({}, asJob), deps(box.db, (url, init) => (seen.push([url, init.body, init.headers]), applied())));
  assertEquals(seen, [[`${B}/functions/v1/business-inbox`, '{"id":  "1", "a": "é"}', {
    "x-deskilo-event": "1",
    "Content-Type": "application/json",
  }]]);
});

Deno.test("a silent server holds up nobody else", async () => {
  const silent = Array.from({ length: 10 }, (_, i) => message(`s${i}`, "https://silent.example.org"));
  const others = Array.from({ length: 20 }, (_, i) => message(`o${i}`));
  const box = outbox([...silent, ...others]);
  let left = others.length;
  let release = () => {};
  // the silent server says nothing before all the others have answered; were they to wait for it, this test would never end
  const held = new Promise<void>((done) => (release = done));
  await handle(post({}, asJob), deps(box.db, async (url) => {
    if (!url.includes("silent")) {
      if (--left === 0) release();
      return applied();
    }
    await held;
    throw new DOMException("timed out", "TimeoutError");
  }));
  assertEquals(Object.values(box.answers).filter((a) => a.outcome === "applied").length, 20);
  assertEquals(box.answers.s0, { outcome: "no_answer" });
});

Deno.test("a run takes no message after its time", async () => {
  const box = outbox([message("1"), message("2")]);
  let clock = 0;
  await handle(post({}, asJob), { ...deps(box.db, applied), now: () => (clock += RUN_BUDGET_MS) });
  assertEquals(box.answers, {});
});

Deno.test("a redirect, a private address, a failure and an endless or unreadable answer are no answer", async () => {
  const to = (res: Response, address = "93.184.216.34") =>
    send(message("1"), safeFetch(() => Promise.resolve(res), () => Promise.resolve([address])) as typeof fetch);
  const none = { outcome: "no_answer" };
  assertEquals(await to(new Response(null, { status: 302, headers: { location: "https://c.example.org" } })), none);
  assertEquals(await to(Response.json({ outcome: "applied" }), "10.0.0.1"), none);
  assertEquals(await to(Response.json({ outcome: "applied" }, { status: 500 })), none);
  assertEquals(await to(new Response("<html>")), none);
  assertEquals(await to(new Response("x".repeat(70000))), none);
  assertEquals(await to(Response.json({ outcome: "applied", answer: [1] })), { outcome: "applied" });
});

Deno.test("a person opens an invitation: the card of the other side, from the server in the invitation only", async () => {
  const question = { ...message("1"), server: B, renews: null };
  const card = { name: "Other", country: "DE", tax_number: "DE1", environment: "live", origin: B, installation_id: "i" };
  const ask = async (reply: unknown) => {
    const res = await handle(post({ action: "open" }, asPerson), deps(outbox([]).db, () => Promise.resolve(Response.json(reply)), personDb(question)));
    return [res.status, await res.json()];
  };
  assertEquals(await ask({ outcome: "applied", answer: { side: "buyer", card } }), [200, {
    side: "buyer", server: B, renews: null, name: "Other", country: "DE", tax_number: "DE1", environment: "live",
  }]);
  assertEquals(await ask({ outcome: "applied", answer: { side: "buyer", card: { ...card, origin: "https://c.example.org" } } }),
    [409, { error: "no_answer", code: "DKR08" }]);
  assertEquals(await ask({ outcome: "unauthorized" }), [409, { error: "unauthorized", code: "DKR07" }]);
  assertEquals(await ask({ outcome: "not_available" }), [409, { error: "not_available", code: "DKR16" }]);
});

Deno.test("a refusal of this server is told before anything is sent", async () => {
  let sent = 0;
  const res = await handle(post({ action: "accept" }, asPerson),
    deps(outbox([]).db, () => (sent++, applied()), personDb(null, { code: "DKR06", message: "this server may not connect with that one" })));
  assertEquals([res.status, (await res.json()).code, sent], [409, "DKR06", 0]);
});

Deno.test("a person agrees: told at once, kept when the answer is lost, refused with its code", async () => {
  const agree = async (reply: () => Promise<Response>, booked: Row) => {
    const box = outbox([message("1")], () => booked);
    const res = await handle(post({ action: "accept" }, asPerson),
      deps(box.db, reply, personDb({ link_id: "l", event_id: "1", state: "waiting_them" })));
    return [res.status, await res.json()];
  };
  assertEquals(await agree(applied, { state: "delivered", outcome: "applied", link: "waiting_them" }),
    [200, { link_id: "l", state: "waiting_them", delivered: true }]);
  assertEquals(await agree(() => Promise.reject(new Error("gone")), { state: "pending", outcome: "no_answer", link: "waiting_them" }),
    [200, { link_id: "l", state: "waiting_them", delivered: false }]);
  assertEquals(await agree(() => Promise.resolve(Response.json({ outcome: "environment_differs" })),
    { state: "refused", outcome: "environment_differs", link: "ended" }), [409, { error: "environment_differs", code: "DKR09" }]);
});

Deno.test("an order for a business at rest on another server waits, and arrives when that business goes on", async () => {
  let resting = true;
  const there = () => Promise.resolve(Response.json({ outcome: resting ? "at_rest" : "applied" }, { status: resting ? 503 : 200 }));
  const first = outbox([message("order")]);
  assertEquals((await (await handle(post({}, asJob), deps(first.db, there))).json()).sent, { pending: 1 });
  assertEquals(first.answers.order, { outcome: "no_answer" }, "never a refusal, which would end the order");
  resting = false;
  const again = outbox([message("order")]);
  assertEquals((await (await handle(post({}, asJob), deps(again.db, there))).json()).sent, { delivered: 1 });
});

Deno.test("why an order was not taken reaches the database with the refusal", async () => {
  const answer = { reason: "too_many_open" };
  const there = () => Promise.resolve(Response.json({ outcome: "order_refused", answer }, { status: 422 }));
  const one = outbox([message("order")]);
  await handle(post({}, asJob), deps(one.db, there));
  assertEquals(one.answers.order, { outcome: "order_refused", answer });
});

Deno.test("the old server of a business that moved says where it is: the message waits, and the database hears the address", async () => {
  const answer = { address: "https://new.example.org" };
  const there = () => Promise.resolve(Response.json({ outcome: "moved", answer }, { status: 503 }));
  const one = outbox([message("order")]);
  assertEquals((await (await handle(post({}, asJob), deps(one.db, there))).json()).sent, { pending: 1 });
  assertEquals(one.answers.order, { outcome: "moved", answer });
  // a person who opens an invitation of that server reads the same as when it does not answer
  const opened = personDb({ url: `${B}/functions/v1/business-inbox`, headers: {}, body: "{}", server: B });
  const res = await handle(post({ action: "open", link: "x" }, asPerson), deps(one.db, there, opened));
  assertEquals([res.status, (await res.json()).code], [409, "DKR08"]);
});
