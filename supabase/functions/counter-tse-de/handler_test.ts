// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 (CS7, slice 2) -- the German till's TSE endpoint against a fake fiskaly SIGN DE v2 whose answers are written
// from the API reference (2.2.3): the access token, the admin login and the client, the transaction PUT at its
// revisions and read back by GET. NOT RUN against the real sandbox: that waits for the owner's commercial terms.
// The fake database is the three service-role functions and the cashier's begin (migration 1068).
import { assertEquals, assertStringIncludes } from "jsr:@std/assert@1";
import { asFetch } from "../_shared/testing/as_fetch.ts";
import { type Deps, handle } from "./handler.ts";

const WS = "00000000-0000-4000-8000-000000000101";
const RECEIPT = "00000000-0000-4000-8000-000000000301";
const TX = "00000000-0000-4000-8000-000000000501";
const TILL = "00000000-0000-4000-8000-000000000401";
const TSS = "00000000-0000-4000-8000-000000000901";
const CLIENT = "00000000-0000-4000-8000-000000000701";
const SECRET = "secret-never-shown";

const SCHEMA = {
  standard_v1: {
    receipt: {
      receipt_type: "RECEIPT",
      amounts_per_vat_rate: [{ vat_rate: "NORMAL", amount: "2.38" }],
      amounts_per_payment_type: [{ payment_type: "CASH", amount: "2.38", currency_code: "EUR" }],
    },
  },
};

/** A finished transaction as the TSE answers it. */
const FINISHED = {
  _type: "TRANSACTION",
  _id: TX,
  state: "FINISHED",
  number: 42,
  time_start: 1764770000,
  time_end: 1764770002,
  latest_revision: 2,
  tss_serial_number: "a1b2c3",
  client_serial_number: "deskilo-till-1",
  qr_code_data: "V0;deskilo-till-1;Kassenbeleg-V1;Beleg^2.38_0.00_0.00_0.00_0.00^2.38:Bar;42;101;...",
  signature: { value: "c2lnbmF0dXJl", algorithm: "ecdsa-plain-SHA256", counter: 101, public_key: "cHVibGlj" },
};

type Call = { method: string; path: string; body?: unknown };

/** A fake fiskaly: each path answers as [script] says, or as the reference describes; every call is kept. */
function fiskaly(script: Partial<Record<string, (call: Call) => Response | "unreachable">> = {}) {
  const calls: Call[] = [];
  const held = new Map<string, unknown>();
  const fetchImpl = asFetch((input, init) => {
    const url = new URL(String(input));
    const path = url.pathname.replace("/api/v2", "") + url.search;
    const call: Call = { method: init?.method ?? "GET", path, body: init?.body ? JSON.parse(String(init.body)) : undefined };
    calls.push(call);
    const key = `${call.method} ${path.replace(/\?.*$/, "")}${url.searchParams.get("tx_revision") ? `@${url.searchParams.get("tx_revision")}` : ""}`;
    const scripted = script[key];
    if (scripted) {
      const r = scripted(call);
      if (r === "unreachable") throw new TypeError("connection refused");
      return r;
    }
    if (key === "POST /auth") return Response.json({ access_token: "tok", access_token_expires_in: 86400 });
    if (key === `POST /tss/${TSS}/admin/auth`) return Response.json({});
    if (key === `POST /tss/${TSS}/admin/logout`) return Response.json({});
    if (key.startsWith(`PUT /tss/${TSS}/client/`)) return Response.json({ _id: key.split("/").pop(), serial_number: "deskilo-till-1", state: "REGISTERED" });
    if (key === `PUT /tss/${TSS}/tx/${TX}@1`) {
      held.set(TX, { _id: TX, state: "ACTIVE", number: 42, latest_revision: 1 });
      return Response.json(held.get(TX));
    }
    if (key === `PUT /tss/${TSS}/tx/${TX}@2`) {
      held.set(TX, FINISHED);
      return Response.json(FINISHED);
    }
    if (key === `GET /tss/${TSS}/tx/${TX}`) {
      return held.has(TX) ? Response.json(held.get(TX)) : Response.json({ status_code: 404, code: "E_TX_NOT_FOUND" }, { status: 404 });
    }
    return Response.json({ status_code: 404, code: "E_NOT_FOUND" }, { status: 404 });
  });
  return { calls, held, fetchImpl };
}

/** The fake database: the cashier's begin answers [begun]; the service role's calls are kept. */
function database(begun: { status: number; body: unknown }) {
  const rpcs: { fn: string; args: Record<string, unknown> }[] = [];
  const asked: { fn: string; args: Record<string, unknown> }[] = [];
  const deps = (fetchImpl: typeof fetch): Deps => ({
    asCashier: (fn, args, bearer) => {
      asked.push({ fn, args });
      return Promise.resolve(bearer === "cashier-token" ? begun : { status: 401, body: { message: "JWT" } });
    },
    rpc: (fn, args) => {
      rpcs.push({ fn, args });
      if (fn === "counter_tse_credentials_resolved") {
        return Promise.resolve({ data: { provider: "fiskaly_sign_de_v2", tss_id: TSS, environment: "test", api_key: "key", api_secret: SECRET, admin_pin: "123456" }, error: null });
      }
      if (fn === "counter_tse_client_v1") return Promise.resolve({ data: { client_id: args.p_client_id }, error: null });
      const answer = (args.p_answer ?? {}) as Record<string, unknown>;
      return Promise.resolve({ data: { state: args.p_state, tx_id: args.p_tx_id, number: answer.number, failure: answer.reason }, error: null });
    },
    fetchImpl,
    newId: () => CLIENT,
  });
  return { rpcs, asked, deps };
}

const begun = (state: string, clientId: string | null = CLIENT, signed: unknown = null) => ({
  status: 200,
  body: { tx_id: TX, state, till_id: TILL, tss_id: TSS, client_id: clientId, schema: SCHEMA, signed },
});

function sign(bearer = "cashier-token", body: unknown = { workspace_id: WS, receipt_id: RECEIPT, revision: 1, tenders: [{ kind: "cash", amount_minor: 238 }] }) {
  return new Request("https://x/functions/v1/counter-tse-de", {
    method: "POST",
    headers: { authorization: `Bearer ${bearer}`, "content-type": "application/json" },
    body: JSON.stringify(body),
  });
}

const recorded = (rpcs: { fn: string; args: Record<string, unknown> }[]) =>
  rpcs.filter((r) => r.fn === "counter_tse_record_v1").map((r) => r.args.p_state);

Deno.test("a sale is started and finished at the TSE once, and recorded signed with its values", async () => {
  const f = fiskaly();
  const db = database(begun("requested"));
  const res = await handle(sign(), db.deps(f.fetchImpl));
  const out = await res.json();
  assertEquals([res.status, out.state, out.tse.number], [200, "signed", 42]);
  assertEquals(f.calls.map((c) => `${c.method} ${c.path}`), [
    "POST /auth",
    `PUT /tss/${TSS}/tx/${TX}?tx_revision=1`,
    `PUT /tss/${TSS}/tx/${TX}?tx_revision=2`,
  ]);
  assertEquals(f.calls[2].body, { state: "FINISHED", client_id: CLIENT, schema: SCHEMA });
  assertEquals(recorded(db.rpcs), ["signed"]);
  const answer = db.rpcs.find((r) => r.fn === "counter_tse_record_v1")!.args.p_answer as Record<string, unknown>;
  assertEquals([answer.number, answer.time_end, (answer.signature as Record<string, unknown>).counter, answer.tss_serial_number], [42, 1764770002, 101, "a1b2c3"]);
});

Deno.test("a till without a client registers one with the admin PIN, and keeps it", async () => {
  const f = fiskaly();
  const db = database(begun("requested", null));
  const out = await (await handle(sign(), db.deps(f.fetchImpl))).json();
  assertEquals(out.state, "signed");
  assertEquals(f.calls.slice(1, 4).map((c) => `${c.method} ${c.path}`), [
    `POST /tss/${TSS}/admin/auth`,
    `PUT /tss/${TSS}/client/${CLIENT}`,
    `POST /tss/${TSS}/admin/logout`,
  ]);
  assertEquals(db.rpcs.find((r) => r.fn === "counter_tse_client_v1")!.args, { p_workspace_id: WS, p_till_id: TILL, p_client_id: CLIENT, p_serial: "deskilo-till-1" });
});

Deno.test("an answer lost while finishing is read back: signed, never started twice", async () => {
  let first = true;
  const f = fiskaly({
    [`PUT /tss/${TSS}/tx/${TX}@2`]: () => {
      if (first) {
        first = false;
        f.held.set(TX, FINISHED); // the TSE signed it, the answer never came back
        return "unreachable";
      }
      return Response.json(FINISHED);
    },
  });
  const db = database(begun("requested"));
  const out = await (await handle(sign(), db.deps(f.fetchImpl))).json();
  assertEquals(out.state, "signed");
  assertEquals(recorded(db.rpcs), ["unknown", "signed"]);
  assertEquals(f.calls.filter((c) => c.path.includes("tx_revision=1")).length, 1, "started once");
  assertEquals(f.calls.at(-1)!.method, "GET");
});

Deno.test("a transaction left unknown is read back first: signed without a PUT", async () => {
  const f = fiskaly();
  f.held.set(TX, FINISHED);
  const db = database(begun("unknown"));
  const out = await (await handle(sign(), db.deps(f.fetchImpl))).json();
  assertEquals(out.state, "signed");
  assertEquals(f.calls.map((c) => c.method), ["POST", "GET"]);
});

Deno.test("the TSE out of reach: the sale goes on, the transaction failed with its reason (AEAO zu § 146a Nr. 1.14)", async () => {
  const f = fiskaly({ "POST /auth": () => "unreachable" });
  const db = database(begun("requested"));
  const out = await (await handle(sign(), db.deps(f.fetchImpl))).json();
  assertEquals([out.state, out.tse.failure], ["failed", "unreachable"]);
  assertEquals(recorded(db.rpcs), ["failed"]);
});

Deno.test("no answer while finishing and none when read back: unknown, then failed as out of reach", async () => {
  const f = fiskaly({ [`PUT /tss/${TSS}/tx/${TX}@2`]: () => "unreachable", [`GET /tss/${TSS}/tx/${TX}`]: () => "unreachable" });
  const db = database(begun("requested"));
  const out = await (await handle(sign(), db.deps(f.fetchImpl))).json();
  assertEquals([out.state, out.tse.failure], ["failed", "unreachable"]);
  assertEquals(recorded(db.rpcs), ["unknown", "failed"]);
});

Deno.test("a refusal of the TSE is a failure with its code, never a sale left unsigned in silence", async () => {
  const f = fiskaly({
    [`PUT /tss/${TSS}/tx/${TX}@2`]: () => Response.json({ status_code: 400, error: "Bad Request", code: "E_TX_SCHEMA", message: "bad" }, { status: 400 }),
  });
  const db = database(begun("requested"));
  const out = await (await handle(sign(), db.deps(f.fetchImpl))).json();
  assertEquals([out.state, out.tse.failure], ["failed", "finish_refused:E_TX_SCHEMA"]);
});

Deno.test("a transaction signed already is answered as it is: nothing reaches the TSE", async () => {
  const f = fiskaly();
  const db = database(begun("signed", CLIENT, { state: "signed", number: 42 }));
  const out = await (await handle(sign(), db.deps(f.fetchImpl))).json();
  assertEquals([out.state, out.tse.number], ["signed", 42]);
  assertEquals(f.calls.length, 0);
  assertEquals(db.rpcs.length, 0);
});

Deno.test("the cashier's refusal is passed on, and nothing reaches the TSE or the secrets", async () => {
  const f = fiskaly();
  const db = database({ status: 400, body: { code: "DKL06", details: '{"reason": "tender_sum"}' } });
  const res = await handle(sign(), db.deps(f.fetchImpl));
  assertEquals([res.status, (await res.json()).code], [400, "DKL06"]);
  assertEquals([f.calls.length, db.rpcs.length], [0, 0]);
});

Deno.test("no bearer, a wrong method or a malformed body is refused before the database", async () => {
  const f = fiskaly();
  const db = database(begun("requested"));
  assertEquals((await handle(sign(""), db.deps(f.fetchImpl))).status, 401);
  assertEquals((await handle(new Request("https://x", { method: "GET" }), db.deps(f.fetchImpl))).status, 405);
  assertEquals((await handle(sign("cashier-token", { workspace_id: "x", receipt_id: RECEIPT, revision: 1, tenders: [] }), db.deps(f.fetchImpl))).status, 400);
  assertEquals(db.rpcs.length, 0);
});

Deno.test("the business's secret never appears in an answer", async () => {
  for (const script of [{}, { "POST /auth": () => "unreachable" as const }]) {
    const f = fiskaly(script);
    const db = database(begun("requested", null));
    const text = await (await handle(sign(), db.deps(f.fetchImpl))).text();
    assertEquals(text.includes(SECRET), false);
    assertStringIncludes(text, '"state"');
  }
});

// #4611 -- a correction is signed like a sale: its transaction asked by the cashier with the correction itself
const CORRECTION = {
  request_id: "6f1c2d3e-4b5a-4c6d-8e7f-9a0b1c2d3e4f",
  original_id: RECEIPT,
  body: { reason: "returned", lines: [{ corrects_line_id: "0c1d2e3f-4a5b-4c6d-8e7f-a0b1c2d3e4f5", quantity: "1" }] },
};

Deno.test("a correction's transaction is asked with the correction, then signed at the TSE like a sale", async () => {
  const f = fiskaly();
  const db = database(begun("requested"));
  const out = await (await handle(sign("cashier-token", { workspace_id: WS, correction: CORRECTION }), db.deps(f.fetchImpl))).json();
  assertEquals(out.state, "signed");
  assertEquals(db.asked, [{
    fn: "counter_tse_correction_begin_v1",
    args: { p_workspace_id: WS, p_request_id: CORRECTION.request_id, p_original_id: RECEIPT, p_body: CORRECTION.body },
  }]);
  assertEquals(recorded(db.rpcs), ["signed"]);
});

Deno.test("a correction without its request, its original or its lines is refused before the database", async () => {
  for (const correction of [{ ...CORRECTION, request_id: "x" }, { ...CORRECTION, original_id: 1 }, { ...CORRECTION, body: [] }, "c"]) {
    const db = database(begun("requested"));
    const res = await handle(sign("cashier-token", { workspace_id: WS, correction }), db.deps(fiskaly().fetchImpl));
    assertEquals(res.status, 400);
    assertEquals(db.asked, []);
  }
});

// #4614 -- a refund or cash paid in or out is signed as a transfer, its transaction asked with the command itself
const TRANSFER = {
  request_id: "7a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d",
  call: { kind: "paid_out", session_id: "1b2c3d4e-5f6a-4b7c-8d9e-0f1a2b3c4d5e", amount_minor: 2000, reason: "expense" },
};

Deno.test("a transfer's transaction is asked with the command, then signed at the TSE like a sale", async () => {
  const f = fiskaly();
  const db = database(begun("requested"));
  const out = await (await handle(sign("cashier-token", { workspace_id: WS, transfer: TRANSFER }), db.deps(f.fetchImpl))).json();
  assertEquals(out.state, "signed");
  assertEquals(db.asked, [{
    fn: "counter_tse_transfer_begin_v1",
    args: { p_workspace_id: WS, p_request_id: TRANSFER.request_id, p_call: TRANSFER.call },
  }]);
});

Deno.test("a transfer without its request or a known kind is refused before the database", async () => {
  for (const transfer of [{ ...TRANSFER, request_id: "x" }, { ...TRANSFER, call: { kind: "gift" } }, { ...TRANSFER, call: [] }, 1]) {
    const db = database(begun("requested"));
    const res = await handle(sign("cashier-token", { workspace_id: WS, transfer }), db.deps(fiskaly().fetchImpl));
    assertEquals(res.status, 400);
    assertEquals(db.asked, []);
  }
});

// #5016 -- a till payment of an invoice is signed as its own transaction: a receipt settling a receivable
const PAYMENT = {
  request_id: "8b2c3d4e-5f6a-4b7c-8d9e-0f1a2b3c4d5e",
  call: {
    kind: "invoice_payment",
    session_id: "1b2c3d4e-5f6a-4b7c-8d9e-0f1a2b3c4d5e",
    invoice_id: "2c3d4e5f-6a7b-4c8d-9e0f-1a2b3c4d5e6f",
    amount_minor: 3000,
    tenders: [{ kind: "cash", amount_minor: 1000 }, { kind: "card", amount_minor: 2000 }],
  },
};

Deno.test("a till payment of an invoice is asked with the payment, then signed at the TSE like a sale", async () => {
  const f = fiskaly();
  const db = database(begun("requested"));
  const out = await (await handle(sign("cashier-token", { workspace_id: WS, transfer: PAYMENT }), db.deps(f.fetchImpl))).json();
  assertEquals(out.state, "signed");
  assertEquals(db.asked, [{
    fn: "counter_tse_transfer_begin_v1",
    args: { p_workspace_id: WS, p_request_id: PAYMENT.request_id, p_call: PAYMENT.call },
  }]);
  assertEquals(recorded(db.rpcs), ["signed"]);
});

Deno.test("the reversal of a payment of an invoice is signed the same way, with the receipt it takes back", async () => {
  const REVERSAL = {
    request_id: "9c3d4e5f-6a7b-4c8d-8e9f-1a2b3c4d5e6f",
    call: {
      kind: "invoice_payment_reversal",
      session_id: "1b2c3d4e-5f6a-4b7c-8d9e-0f1a2b3c4d5e",
      receipt_id: "3d4e5f6a-7b8c-4d9e-8f1a-2b3c4d5e6f7a",
    },
  };
  const f = fiskaly();
  const db = database(begun("requested"));
  const out = await (await handle(sign("cashier-token", { workspace_id: WS, transfer: REVERSAL }), db.deps(f.fetchImpl))).json();
  assertEquals(out.state, "signed");
  assertEquals(db.asked, [{
    fn: "counter_tse_transfer_begin_v1",
    args: { p_workspace_id: WS, p_request_id: REVERSAL.request_id, p_call: REVERSAL.call },
  }]);
  assertEquals(recorded(db.rpcs), ["signed"]);
});
