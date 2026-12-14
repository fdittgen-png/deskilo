// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4931 -- a German sale's transaction from its first line to its one outcome, against a fake fiskaly SIGN DE v2 that
// keeps each transaction at its latest revision as the API reference (2.2.3) describes: started ACTIVE at the first
// line, updated at each change, finished by the payment after the revision it holds, or cancelled before the tender, by
// the sweep after a session closed, or read back when its answer was lost. NOT RUN against the real sandbox: that waits
// on the owner's commercial terms with the provider.
import { assertEquals } from "jsr:@std/assert@1";
import { asFetch } from "../_shared/testing/as_fetch.ts";
import { type Deps, handle } from "./handler.ts";

const WS = "00000000-0000-4000-8000-000000000101";
const RECEIPT = "00000000-0000-4000-8000-000000000301";
const TX = "00000000-0000-4000-8000-000000000501";
const TX2 = "00000000-0000-4000-8000-000000000502";
const TILL = "00000000-0000-4000-8000-000000000401";
const TSS = "00000000-0000-4000-8000-000000000901";
const CLIENT = "00000000-0000-4000-8000-000000000701";
const SCHEMA = { standard_v1: { receipt: { receipt_type: "RECEIPT", amounts_per_vat_rate: [{ vat_rate: "NORMAL", amount: "2.38" }] } } };

type Held = { state: string; latest_revision: number; number?: number; time_end?: number; signature?: { value: string; counter: number } };

/** A fake fiskaly keeping each transaction at its latest revision; [down] answers nothing at all. */
function fiskaly(opts: { down?: boolean } = {}) {
  const calls: string[] = [];
  const bodies: unknown[] = [];
  const held = new Map<string, Held>();
  const fetchImpl = asFetch((input, init) => {
    if (opts.down) throw new TypeError("connection refused");
    const url = new URL(String(input));
    const path = url.pathname.replace("/api/v2", "");
    const method = init?.method ?? "GET";
    const body = init?.body ? JSON.parse(String(init.body)) : undefined;
    calls.push(`${method} ${path}${url.search}`);
    bodies.push(body);
    if (path === "/auth") return Response.json({ access_token: "tok" });
    if (path.includes("/admin/")) return Response.json({});
    if (path.includes("/client/")) return Response.json({ serial_number: "deskilo-till-1" });
    const tx = path.split("/").pop()!;
    if (method === "GET") {
      return held.has(tx) ? Response.json(held.get(tx)) : Response.json({ code: "E_TX_NOT_FOUND" }, { status: 404 });
    }
    const revision = Number(url.searchParams.get("tx_revision"));
    const was = held.get(tx);
    if ((was?.latest_revision ?? 0) + 1 !== revision) return Response.json({ code: "E_TX_REVISION" }, { status: 409 });
    const next: Held = body.state === "ACTIVE"
      ? { state: "ACTIVE", latest_revision: revision }
      : { state: body.state, latest_revision: revision, number: 42, time_end: 1764770002, signature: { value: "c2ln", counter: 7 } };
    held.set(tx, next);
    return Response.json({ ...next, time_start: 1764770000 });
  });
  return { calls, bodies, held, fetchImpl };
}

/** The fake database: the cashier's calls answer [answers] by function; the service role's are kept. */
function database(answers: Record<string, unknown>) {
  const rpcs: { fn: string; args: Record<string, unknown> }[] = [];
  const asked: { fn: string; args: Record<string, unknown> }[] = [];
  const deps = (fetchImpl: typeof fetch): Deps => ({
    asCashier: (fn, args) => {
      asked.push({ fn, args });
      return Promise.resolve({ status: 200, body: answers[fn] });
    },
    rpc: (fn, args) => {
      rpcs.push({ fn, args });
      if (fn === "counter_tse_credentials_resolved") {
        return Promise.resolve({ data: { tss_id: TSS, api_key: "key", api_secret: "secret", admin_pin: "123456" }, error: null });
      }
      if (fn === "counter_tse_client_v1") return Promise.resolve({ data: {}, error: null });
      const answer = (args.p_answer ?? {}) as Record<string, unknown>;
      return Promise.resolve({ data: { state: args.p_state, provider_revision: answer.revision, number: answer.number }, error: null });
    },
    fetchImpl,
    newId: () => CLIENT,
  });
  return { rpcs, asked, deps };
}

const tx = (over: Record<string, unknown> = {}) => ({
  tx_id: TX, state: "requested", till_id: TILL, tss_id: TSS, client_id: CLIENT, schema: SCHEMA, signed: null,
  provider_revision: 0, tendered: false, closing: false, ...over,
});

function post(body: Record<string, unknown>) {
  return new Request("https://x/functions/v1/counter-tse-de", {
    method: "POST",
    headers: { authorization: "Bearer cashier-token", "content-type": "application/json" },
    body: JSON.stringify({ workspace_id: WS, ...body }),
  });
}

const life = (action: string) => post({ lifecycle: { receipt_id: RECEIPT, action } });
const recorded = (rpcs: { fn: string; args: Record<string, unknown> }[]) =>
  rpcs.filter((r) => r.fn === "counter_tse_record_v1").map((r) => `${r.args.p_state}@${(r.args.p_answer as { revision?: number }).revision ?? "-"}`);

Deno.test("the first line starts the transaction ACTIVE at the TSE, and the provider's revision is recorded", async () => {
  const f = fiskaly();
  const db = database({ counter_tse_lifecycle_v1: tx() });
  const out = await (await handle(life("sync"), db.deps(f.fetchImpl))).json();
  assertEquals(out.provider_revision, 1);
  assertEquals(f.calls.at(-1), `PUT /tss/${TSS}/tx/${TX}?tx_revision=1`);
  assertEquals(f.bodies.at(-1), { state: "ACTIVE", client_id: CLIENT });
  assertEquals(db.asked[0], { fn: "counter_tse_lifecycle_v1", args: { p_workspace_id: WS, p_receipt_id: RECEIPT, p_action: "sync" } });
  assertEquals(recorded(db.rpcs), ["active@1"]);
});

Deno.test("a change of the basket updates the same transaction at the next revision, with the basket as it is", async () => {
  const f = fiskaly();
  f.held.set(TX, { state: "ACTIVE", latest_revision: 1 });
  const db = database({ counter_tse_lifecycle_v1: tx({ provider_revision: 1 }) });
  await handle(life("sync"), db.deps(f.fetchImpl));
  assertEquals(f.calls.at(-1), `PUT /tss/${TSS}/tx/${TX}?tx_revision=2`);
  assertEquals(f.bodies.at(-1), { state: "ACTIVE", client_id: CLIENT, schema: SCHEMA });
  assertEquals(recorded(db.rpcs), ["active@2"]);
});

Deno.test("an update that crossed another is read back: the revision the TSE holds is recorded", async () => {
  const f = fiskaly();
  f.held.set(TX, { state: "ACTIVE", latest_revision: 3 });
  const db = database({ counter_tse_lifecycle_v1: tx({ provider_revision: 1 }) });
  await handle(life("sync"), db.deps(f.fetchImpl));
  assertEquals(f.calls.slice(-2), [`PUT /tss/${TSS}/tx/${TX}?tx_revision=2`, `GET /tss/${TSS}/tx/${TX}`]);
  assertEquals(recorded(db.rpcs), ["active@3"]);
});

Deno.test("the TSE out of reach at the start: nothing is recorded, the transaction stays open with its identity", async () => {
  const db = database({ counter_tse_lifecycle_v1: tx() });
  const out = await (await handle(life("sync"), db.deps(fiskaly({ down: true }).fetchImpl))).json();
  assertEquals([out.state, out.provider], ["requested", "unreachable"]);
  assertEquals(recorded(db.rpcs), []);
});

Deno.test("while the payment finishes it, a sync sends nothing", async () => {
  const f = fiskaly();
  const db = database({ counter_tse_lifecycle_v1: tx({ provider_revision: 1, tendered: true }) });
  const out = await (await handle(life("sync"), db.deps(f.fetchImpl))).json();
  assertEquals([out.state, f.calls.length, db.rpcs.length], ["requested", 0, 0]);
});

Deno.test("the payment finishes the transaction the first line started, after the revision the TSE holds", async () => {
  const f = fiskaly();
  f.held.set(TX, { state: "ACTIVE", latest_revision: 2 });
  const db = database({ counter_tse_begin_v1: tx({ provider_revision: 2, tendered: true }) });
  const out = await (await handle(post({ receipt_id: RECEIPT, revision: 3, tenders: [{ kind: "cash", amount_minor: 238 }] }), db.deps(f.fetchImpl))).json();
  assertEquals(out.state, "signed");
  assertEquals(f.calls.filter((c) => c.startsWith("PUT")), [`PUT /tss/${TSS}/tx/${TX}?tx_revision=3`]);
  assertEquals(recorded(db.rpcs), ["signed@3"]);
});

Deno.test("a finish that crossed an update is read back and sent once more after it: never a failure for it", async () => {
  const f = fiskaly();
  f.held.set(TX, { state: "ACTIVE", latest_revision: 3 });
  const db = database({ counter_tse_begin_v1: tx({ provider_revision: 2, tendered: true }) });
  const out = await (await handle(post({ receipt_id: RECEIPT, revision: 3, tenders: [{ kind: "cash", amount_minor: 238 }] }), db.deps(f.fetchImpl))).json();
  assertEquals(out.state, "signed");
  assertEquals(recorded(db.rpcs), ["signed@4"]);
});

Deno.test("cancelled before the tender: cancelled at the next revision, the TSE's answer kept", async () => {
  const f = fiskaly();
  f.held.set(TX, { state: "ACTIVE", latest_revision: 2 });
  const db = database({ counter_tse_lifecycle_v1: tx({ provider_revision: 2, closing: true }) });
  const out = await (await handle(life("cancel"), db.deps(f.fetchImpl))).json();
  assertEquals(out.state, "cancelled");
  assertEquals(f.bodies.at(-1), { state: "CANCELLED", client_id: CLIENT });
  assertEquals(recorded(db.rpcs), ["cancelled@3"]);
});

Deno.test("a cancellation finds the sale signed already: it is recorded signed, never cancelled", async () => {
  const f = fiskaly();
  f.held.set(TX, { state: "FINISHED", latest_revision: 3, number: 42, time_end: 1764770002, signature: { value: "c2ln", counter: 7 } });
  const db = database({ counter_tse_lifecycle_v1: tx({ provider_revision: 2, tendered: true, closing: true }) });
  const out = await (await handle(life("cancel"), db.deps(f.fetchImpl))).json();
  assertEquals(out.state, "signed");
  assertEquals(f.calls.filter((c) => c.startsWith("PUT")), []);
});

Deno.test("a start that never reached the TSE is cancelled without a call", async () => {
  const f = fiskaly();
  const db = database({ counter_tse_lifecycle_v1: tx({ closing: true, client_id: null }) });
  const out = await (await handle(life("emptied"), db.deps(f.fetchImpl))).json();
  assertEquals([out.state, f.calls.length], ["cancelled", 0]);
  const unknown = database({ counter_tse_lifecycle_v1: tx({ closing: true }) });
  assertEquals((await (await handle(life("cancel"), unknown.deps(f.fetchImpl))).json()).state, "cancelled");
  assertEquals((unknown.rpcs.at(-1)!.args.p_answer as Record<string, unknown>).never_started, true);
});

Deno.test("the TSE out of reach at a cancellation: the transaction stays marked, nothing is recorded", async () => {
  const db = database({ counter_tse_lifecycle_v1: tx({ provider_revision: 1, closing: true }) });
  const out = await (await handle(life("cancel"), db.deps(fiskaly({ down: true }).fetchImpl))).json();
  assertEquals([out.state, out.closing], ["requested", true]);
  assertEquals(recorded(db.rpcs), []);
});

Deno.test("the sweep closes every transaction marked for its cancellation, and says how many still wait", async () => {
  const f = fiskaly();
  f.held.set(TX, { state: "ACTIVE", latest_revision: 1 });
  const db = database({
    counter_tse_sweep_v1: { pending: [tx({ provider_revision: 1, closing: true }), tx({ tx_id: TX2, closing: true, client_id: null })], remaining: 3 },
  });
  const out = await (await handle(post({ sweep: {} }), db.deps(f.fetchImpl))).json();
  assertEquals(out, { closed: 2, waiting: 3 });
  assertEquals(recorded(db.rpcs), ["cancelled@2", "cancelled@-"]);
  assertEquals(db.asked[0].fn, "counter_tse_sweep_v1");
});

Deno.test("a sale without a transaction has none to sync; a malformed lifecycle is refused before the database", async () => {
  const db = database({ counter_tse_lifecycle_v1: { state: "none" } });
  assertEquals((await (await handle(life("sync"), db.deps(fiskaly().fetchImpl))).json()).state, "none");
  for (const lifecycle of [{ receipt_id: RECEIPT, action: "pause" }, { receipt_id: "x", action: "sync" }, "l"]) {
    const none = database({});
    assertEquals((await handle(post({ lifecycle }), none.deps(fiskaly().fetchImpl))).status, 400);
    assertEquals(none.asked, []);
  }
});
