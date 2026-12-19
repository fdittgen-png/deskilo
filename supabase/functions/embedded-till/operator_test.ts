// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4454 (slice 2) -- the cashier and the board's commands. A board asks for a cashier with its lease token's sha256; a
// cashier's verified token is sealed (AES-GCM, bound to the board, the cashier and their sign-in) and handed to the
// grant as the cashier, never in clear; without the function's key nothing is issued. A command is one of three, its
// arguments checked, the workspace and till taken from the lease, the cashier's token opened only for its binding, the
// call made as the cashier with every digit kept both ways; a refusal keeps its code, and a lost or unreadable answer
// is uncertain. The database's own rules are pgTAP 603's.
import { assert, assertEquals } from "jsr:@std/assert@1";
import { ANSWER_MAX_BYTES, COMMANDS, handle, MAX_COMMAND_BYTES, type RestCall, type Verified } from "./handler.ts";

const DEVICE = "11111111-1111-4111-8111-111111111111";
const TERMINAL = "33333333-3333-4333-8333-333333333333";
const WS = "44444444-4444-4444-8444-444444444444";
const TILL = "55555555-5555-4555-8555-555555555555";
const USER = "66666666-6666-4666-8666-666666666666";
const SESSION = "77777777-7777-4777-8777-777777777777";
const REQUEST = "22222222-2222-4222-8222-222222222222";
const SECRET = "ab".repeat(32);
const TOKEN = "cd".repeat(32);
const BEARER = "header.payload.signature";
type Args = Record<string, unknown>;

const key = await crypto.subtle.importKey("raw", new Uint8Array(32).fill(7), "AES-GCM", false, ["encrypt", "decrypt"]);
const otherKey = await crypto.subtle.importKey("raw", new Uint8Array(32).fill(9), "AES-GCM", false, ["encrypt", "decrypt"]);
const hex = (b: Uint8Array) => Array.from(b, (x) => x.toString(16).padStart(2, "0")).join("");
const unhex = (h: string) => Uint8Array.from(h.match(/../g)!.map((x) => parseInt(x, 16)));
const b64 = (b: Uint8Array) => btoa(String.fromCharCode(...b));
const sha = async (t: string) => hex(new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(t))));
const bind = (t: string, u: string, s: string) => new TextEncoder().encode(`deskilo-till-lease:v1|${t}|${u}|${s}`);

async function sealed(k: CryptoKey, bearer: string, t = TERMINAL, u = USER, s = SESSION) {
  const nonce = crypto.getRandomValues(new Uint8Array(12));
  const c = new Uint8Array(await crypto.subtle.encrypt({ name: "AES-GCM", iv: nonce, additionalData: bind(t, u, s) }, k, new TextEncoder().encode(bearer)));
  return { token_ciphertext: b64(c), token_nonce: b64(nonce) };
}

async function lease(over: Args = {}) {
  return {
    ok: true, lease_id: "l", workspace_id: WS, terminal_id: TERMINAL, till_id: TILL, member_id: "m", user_id: USER,
    auth_session_id: SESSION, expires_at: "2026-12-01T00:00:00Z", ...(await sealed(key, BEARER)), ...over,
  };
}

function deps(answer: unknown, rest: { status: number; text: string } | Error = { status: 200, text: '{"ok":true}' }, k: CryptoKey | null = key) {
  const rpcCalls: { fn: string; args: Args }[] = [];
  const restCalls: { fn: string; body: string; bearer: string }[] = [];
  const call: RestCall = (fn, body, bearer) => {
    restCalls.push({ fn, body, bearer });
    if (rest instanceof Error) return Promise.reject(rest);
    return Promise.resolve({ status: rest.status, bytes: new TextEncoder().encode(rest.text) });
  };
  const verified: Verified = { userId: USER, sessionId: SESSION, expiresAt: new Date("2026-12-01T00:00:00Z") };
  return {
    rpcCalls,
    restCalls,
    deps: {
      rpc: (fn: string, args: Args) => {
        rpcCalls.push({ fn, args });
        return Promise.resolve({ data: answer, error: null });
      },
      allow: () => true,
      verify: (b: string) => Promise.resolve(b === BEARER ? verified : null),
      tokenKey: k,
      rest: call,
    },
  };
}

const post = (body: unknown, bearer?: string) =>
  new Request("http://x/embedded-till", {
    method: "POST",
    body: typeof body === "string" ? body : JSON.stringify(body),
    headers: bearer ? { authorization: `Bearer ${bearer}` } : {},
  });

const command = (op: string, args: unknown = {}) =>
  JSON.stringify({ action: "command", device_id: DEVICE, secret: SECRET, lease_token: TOKEN, op, args });

Deno.test("the board asks for a cashier with its lease token's sha256, nothing else", async () => {
  const d = deps({ ok: true, request_expires_at: "x" });
  const res = await handle(post({ action: "operator.request", device_id: DEVICE, secret: SECRET, lease_hash: "ef".repeat(32) }), d.deps);
  assertEquals(await res.json(), { ok: true, request_expires_at: "x" });
  assertEquals(d.rpcCalls, [{ fn: "till_terminal_lease_request_v1", args: { p_device_id: DEVICE, p_secret: SECRET, p_lease_hash: "ef".repeat(32) } }]);
});

Deno.test("a cashier authorizes the board as themselves: their token sealed for the board and their sign-in", async () => {
  const d = deps(null, { status: 200, text: `{"lease_id":"l","member_id":"m","expires_at":"x"}` });
  const res = await handle(post({ action: "operator.authorize", terminal_id: TERMINAL }, BEARER), d.deps);
  assertEquals((await res.json()).ok, true);
  assertEquals(d.rpcCalls.length, 0, "the grant is made as the cashier, never as the service role");
  const [{ fn, body, bearer }] = d.restCalls;
  assertEquals([fn, bearer], ["till_terminal_lease_grant_v1", BEARER]);
  assert(!body.includes(BEARER), "the token never travels in clear to the database");
  const sent = JSON.parse(body);
  const nonce = unhex(sent.p_token_nonce.slice(2)), c = unhex(sent.p_token_ciphertext.slice(2));
  const plain = await crypto.subtle.decrypt({ name: "AES-GCM", iv: nonce, additionalData: bind(TERMINAL, USER, SESSION) }, key, c);
  assertEquals(new TextDecoder().decode(plain), BEARER);
  assertEquals(sent.p_token_expires_at, "2026-12-01T00:00:00.000Z");
});

Deno.test("no key, no verified bearer, no lease", async () => {
  let res = await handle(post({ action: "operator.authorize", terminal_id: TERMINAL }, BEARER), deps(null, undefined, null).deps);
  assertEquals([res.status, (await res.json()).reason], [503, "terminal_not_configured"]);
  res = await handle(post({ action: "operator.authorize", terminal_id: TERMINAL }, "forged"), deps(null).deps);
  assertEquals([res.status, (await res.json()).reason], [401, "operator_revoked"]);
  res = await handle(post({ action: "operator.authorize", terminal_id: TERMINAL }), deps(null).deps);
  assertEquals([res.status, (await res.json()).reason], [401, "operator_revoked"]);
});

Deno.test("a draft goes to the till as the cashier, its workspace and till the lease's, every digit kept", async () => {
  const answer = '{"receipt_id":"r","revision":1,"total_minor":9007199254740993,"vat":20.0}';
  const d = deps(await lease(), { status: 200, text: answer });
  // the board's own bytes: a JavaScript number would already have rounded 2^53 + 1
  const raw = command("draft", { request_id: REQUEST, receipt_id: null, expected_revision: 0, lines: "LINES" })
    .replace('"LINES"', '[{"item_id":"i","quantity":"2","unit_price_minor":9007199254740993}]');
  const res = await handle(post(raw), d.deps);
  const scope = `"scope":{"workspace_id":"${WS}","device_id":"${DEVICE}","request_id":"${REQUEST}","receipt_id":null,"expected_revision":0}`;
  assertEquals(await res.text(), `{"ok":true,"result":${answer.slice(0, -1)},${scope}}}`, "the answer comes back byte for byte, with what it was for");
  assertEquals(d.rpcCalls[0], { fn: "till_terminal_lease_resolve_v1", args: { p_device_id: DEVICE, p_secret: SECRET, p_lease_hash: await sha(TOKEN) } });
  const [{ fn, body, bearer }] = d.restCalls;
  assertEquals([fn, bearer], ["counter_board_receipt_draft_v1", BEARER]);
  assertEquals(body,
    `{"p_workspace_id":"${WS}","p_till_id":"${TILL}","p_request_id":"${REQUEST}","p_receipt_id":null,"p_expected_revision":0,` +
      `"p_lines":[{"item_id":"i","quantity":"2","unit_price_minor":9007199254740993}]}`);
});

Deno.test("a board's command acts only on its own till's receipts: a finalize goes to the board function with the lease's till", async () => {
  const d = deps(await lease(), { status: 200, text: '{"number":"T-1"}' });
  const res = await handle(post(command("finalize", { request_id: REQUEST, receipt_id: REQUEST, expected_revision: 2, tenders: [] })), d.deps);
  assertEquals((await res.json()).ok, true);
  const [{ fn, body }] = d.restCalls;
  assertEquals(fn, "counter_board_receipt_finalize_v1");
  assertEquals(body,
    `{"p_workspace_id":"${WS}","p_till_id":"${TILL}","p_request_id":"${REQUEST}","p_receipt_id":"${REQUEST}","p_expected_revision":2,"p_tenders":[]}`);
  for (const spec of Object.values(COMMANDS)) {
    if (spec.args.includes("receipt_id")) assertEquals(spec.fn.startsWith("counter_board_"), true, spec.fn);
  }
});

Deno.test("the board reads its lease's till only: the catalogue and the roll carry the lease's till", async () => {
  for (const [op, args, fn, body] of [
    ["catalogue", { max: 8 }, "counter_board_catalogue_v1", `{"p_workspace_id":"${WS}","p_till_id":"${TILL}","p_max":8}`],
    ["roll", {}, "counter_board_open_draft_v1", `{"p_workspace_id":"${WS}","p_till_id":"${TILL}"}`],
  ] as const) {
    const d = deps(await lease(), { status: 200, text: "null" });
    const res = await handle(post(command(op, args)), d.deps);
    assertEquals((await res.json()).ok, true, op);
    assertEquals([d.restCalls[0].fn, d.restCalls[0].body], [fn, body], op);
  }
  for (const bad of [command("catalogue", { max: 0 }), command("catalogue", { max: 33 }), command("roll", { till_id: TILL })]) {
    const d = deps(await lease());
    assertEquals((await (await handle(post(bad), d.deps)).json()).reason, "protocol_unsupported", bad);
  }
});

Deno.test("a catalogue reaches the board with its profile: protocol, what it requires and its digest (#4452)", async () => {
  const cat = '{"items":[{"id":"t","name":"Tea","price_cents":9007199254740993}],"layout":null}';
  const d = deps(await lease(), { status: 200, text: cat });
  const res = await (await handle(post(command("catalogue", { max: 8 })), d.deps)).text();
  assertEquals(res.includes('"price_cents":9007199254740993'), true, "the price keeps every digit");
  const profile = JSON.parse(res).result.profile;
  assertEquals(profile.protocol, { major: 1, minor: 0 });
  assertEquals(profile.capabilities_required, ["basket", "cash", "next_customer"]);
  assertEquals(profile.digest, await sha('{"items":[{"id":"t","name":"Tea","price_cents":9007199254740993}]}'));
  const roll = deps(await lease(), { status: 200, text: "{}" });
  assertEquals(JSON.parse(await (await handle(post(command("roll", {})), roll.deps)).text()).result, {}, "only the catalogue carries one");
});

Deno.test("a draft or finalize answer names what it was for: the contract's scope cases; a refusal names none (#4454)", async () => {
  const url = new URL("../../../contracts/embedded_till/v1/fixtures/scope_cases.json", import.meta.url);
  const doc = JSON.parse(await Deno.readTextFile(url));
  assertEquals(doc.board, { workspace_id: WS, device_id: DEVICE });
  for (const c of doc.adapter) {
    const d = deps(await lease(), { status: 200, text: '{"receipt_id":"r","number":"T-1","currency":"EUR"}' });
    const res = await (await handle(post(command(c.op, c.args)), d.deps)).json();
    assertEquals(res.result.scope, c.scope, c.name);
    assertEquals(res.result.number, "T-1", c.name);
  }
  const refused = deps(await lease(), { status: 400, text: '{"code":"DKL10"}' });
  const res = await (await handle(post(command("finalize", doc.adapter[0].args)), refused.deps)).json();
  assertEquals([res.reason, res.scope, res.result], ["refused", undefined, undefined]);
  const cat = deps(await lease(), { status: 200, text: '{"items":[]}' });
  assertEquals((await (await handle(post(command("catalogue", {})), cat.deps)).json()).result.scope, undefined, "only a draft or finalize");
});

Deno.test("the board names no workspace, no till and no function: anything else is no command", async () => {
  for (
    const bad of [
      command("refund"),
      command("draft", { request_id: REQUEST, lines: [], workspace_id: WS }),
      command("draft", { request_id: REQUEST, lines: [], till_id: TILL }),
      command("draft", { request_id: "not-a-uuid", lines: [] }),
      command("draft", { request_id: REQUEST, lines: {} }),
      command("finalize", { request_id: REQUEST, expected_revision: -1, tenders: [] }),
      command("finalize", { request_id: REQUEST, expected_revision: 9223372036854775808n.toString(), tenders: [] }),
    ]
  ) {
    const d = deps(await lease());
    const res = await handle(post(bad), d.deps);
    assertEquals([res.status, (await res.json()).reason, d.rpcCalls.length], [400, "protocol_unsupported", 0], bad);
  }
});

Deno.test("the lease's refusal comes back, and a token sealed for another board or by another key opens nothing", async () => {
  let d = deps({ ok: false, reason: "operator_expired" });
  assertEquals(await (await handle(post(command("readiness")), d.deps)).json(), { ok: false, reason: "operator_expired" });
  assertEquals(d.restCalls.length, 0);
  for (const over of [await sealed(key, BEARER, "99999999-9999-4999-8999-999999999999"), await sealed(otherKey, BEARER)]) {
    d = deps(await lease(over));
    assertEquals((await (await handle(post(command("readiness")), d.deps)).json()).reason, "operator_revoked");
    assertEquals(d.restCalls.length, 0);
  }
});

Deno.test("a refusal keeps its code; a lost, failed or unreadable financial answer is uncertain", async () => {
  let d = deps(await lease(), { status: 400, text: '{"code":"DKL02","details":"{\\"reason\\": \\"item\\"}","message":"x"}' });
  assertEquals(await (await handle(post(command("draft", { request_id: REQUEST, lines: [] })), d.deps)).json(),
    { ok: false, reason: "refused", code: "DKL02", detail: '{"reason": "item"}' });
  for (const rest of [new Error("timeout"), { status: 503, text: "" }, { status: 200, text: "{not json" }, { status: 400, text: '{"code":"XX000"}' }]) {
    d = deps(await lease(), rest);
    const res = await handle(post(command("finalize", { request_id: REQUEST, receipt_id: REQUEST, expected_revision: 2, tenders: [] })), d.deps);
    assertEquals((await res.json()).reason, "uncertain", JSON.stringify(rest));
  }
  d = deps(await lease(), { status: 401, text: '{"code":"PGRST301"}' });
  assertEquals((await (await handle(post(command("readiness")), d.deps)).json()).reason, "operator_expired");
});

Deno.test("terminal_bounds: the largest command and the largest answer pass, one byte more is refused, never in part (#4454)", async () => {
  const pad = (n: number) => command("draft", { request_id: REQUEST, receipt_id: null, expected_revision: null, lines: ["x".repeat(n)] });
  const room = MAX_COMMAND_BYTES - pad(0).length;
  assertEquals(pad(room).length, MAX_COMMAND_BYTES);
  let d = deps(await lease(), { status: 200, text: '{"receipt_id":"r"}' });
  assertEquals((await (await handle(post(pad(room)), d.deps)).json()).ok, true, "the largest command");
  d = deps(await lease());
  const over = await handle(post(pad(room + 1)), d.deps);
  assertEquals([over.status, (await over.json()).reason, d.rpcCalls.length, d.restCalls.length], [413, "payload_too_large", 0, 0], "one byte more");
  const answer = (n: number) => `{"receipt_id":"r","number":"T-1","pad":"${"x".repeat(n)}"}`;
  const fill = ANSWER_MAX_BYTES - answer(0).length;
  const finalize = command("finalize", { request_id: REQUEST, receipt_id: REQUEST, expected_revision: 2, tenders: [] });
  d = deps(await lease(), { status: 200, text: answer(fill) });
  const res = await (await handle(post(finalize), d.deps)).json();
  assertEquals([res.ok, res.result.number], [true, "T-1"], "the largest answer");
  d = deps(await lease(), { status: 200, text: answer(fill + 1) });
  assertEquals(await (await handle(post(finalize), d.deps)).json(), { ok: false, reason: "uncertain" }, "one byte more: uncertain, nothing of it passed on");
});

Deno.test("a command past its ceiling is refused before anything", async () => {
  const d = deps(await lease());
  const res = await handle(post(command("draft", { request_id: REQUEST, lines: ["x".repeat(17000)] })), d.deps);
  assertEquals([res.status, d.rpcCalls.length], [413, 0]);
});

Deno.test("a payment whose answer was lost is sent again as the same request, and the till takes it once (#4456)", async () => {
  // the till's side: a request id is taken once; its answer is kept and given again for the same request
  const taken = new Map<string, { body: string; answer: string }>();
  let effects = 0, drop = true;
  const rest: RestCall = (_fn, body, _bearer) => {
    const id = JSON.parse(body).p_request_id as string;
    const kept = taken.get(id);
    if (kept && kept.body !== body) {
      return Promise.resolve({ status: 400, bytes: new TextEncoder().encode('{"code":"DKG30","details":"{\\"reason\\": \\"request_changed\\"}"}') });
    }
    if (!kept) {
      effects++;
      taken.set(id, { body, answer: '{"receipt_id":"r","number":"T-7","replayed":false}' });
    }
    if (drop) { drop = false; return Promise.reject(new Error("connection reset")); }   // committed, the answer lost
    const answer = kept ? '{"receipt_id":"r","number":"T-7","replayed":true}' : taken.get(id)!.answer;
    return Promise.resolve({ status: 200, bytes: new TextEncoder().encode(answer) });
  };
  const finalize = command("finalize", { request_id: REQUEST, receipt_id: REQUEST, expected_revision: 2, tenders: [{ kind: "cash", amount_minor: "1250" }] });
  const first = deps(await lease());
  const lost = await handle(post(finalize), { ...first.deps, rest });
  assertEquals([lost.status, (await lost.json()).reason], [503, "uncertain"], "a lost answer is uncertain, never a refusal");
  // the cashier's next lease (another sign-in of the same cashier): the board sends the attempt it kept, unchanged
  const renewed = deps(await lease({ auth_session_id: "88888888-8888-4888-8888-888888888888", ...(await sealed(key, BEARER, TERMINAL, USER, "88888888-8888-4888-8888-888888888888")) }));
  const again = await (await handle(post(finalize), { ...renewed.deps, rest })).json();
  assertEquals([again.ok, again.result.number, again.result.replayed], [true, "T-7", true], "the same number, as a replay");
  assertEquals(effects, 1, "one sale");
  assertEquals(taken.size, 1, "under one request id");
  // the same request with another payment is not taken: the board's kept attempt stays uncertain
  const changed = command("finalize", { request_id: REQUEST, receipt_id: REQUEST, expected_revision: 2, tenders: [{ kind: "cash", amount_minor: "2000" }] });
  assertEquals((await (await handle(post(changed), { ...renewed.deps, rest })).json()).reason, "uncertain");
  assertEquals(effects, 1, "and still one sale");
});

Deno.test("a request id held by another cashier's request, or by other values, leaves the payment uncertain (#4456)", async () => {
  for (const code of ["DKG31", "DKG30"]) {
    const d = deps(await lease(), { status: 400, text: `{"code":"${code}","details":null,"message":"x"}` });
    const fin = await handle(post(command("finalize", { request_id: REQUEST, receipt_id: REQUEST, expected_revision: 2, tenders: [] })), d.deps);
    assertEquals([fin.status, (await fin.json()).reason], [502, "uncertain"], code);
    const draft = await handle(post(command("draft", { request_id: REQUEST, lines: [] })), d.deps);
    assertEquals((await draft.json()).reason, "uncertain", `${code}: a draft's answer is not known either`);
  }
  // another code keeps its refusal
  const d = deps(await lease(), { status: 400, text: '{"code":"DKL04","details":null,"message":"x"}' });
  const res = await handle(post(command("finalize", { request_id: REQUEST, receipt_id: REQUEST, expected_revision: 2, tenders: [] })), d.deps);
  assertEquals(await res.json(), { ok: false, reason: "refused", code: "DKL04", detail: null });
});

// #4457 -- the till's session through the board's command: each to its board function with the lease's till (1198)
Deno.test("a session command goes to its board function with the lease's till, every value under its own name (#4457)", async () => {
  const S = "88888888-8888-4888-8888-888888888888";
  const base = `"p_workspace_id":"${WS}","p_till_id":"${TILL}"`;
  for (const [op, args, fn, body] of [
    ["session", {}, "counter_board_session_v1", `{${base}}`],
    ["session_open", { request_id: REQUEST, float_minor: 5000, denominations: { "2000": 2, "500": 2 } }, "counter_board_session_open_v1",
      `{${base},"p_request_id":"${REQUEST}","p_float_minor":5000,"p_denominations":{"500":2,"2000":2}}`],
    ["session_open", { request_id: REQUEST, float_minor: 0 }, "counter_board_session_open_v1",
      `{${base},"p_request_id":"${REQUEST}","p_float_minor":0,"p_denominations":null}`],
    ["cash_entry", { request_id: REQUEST, session_id: S, kind: "paid_out", amount_minor: 300, reason: "expense" }, "counter_board_cash_entry_v1",
      `{${base},"p_request_id":"${REQUEST}","p_session_id":"${S}","p_kind":"paid_out","p_amount_minor":300,"p_reason":"expense"}`],
    ["session_expected", { session_id: S }, "counter_board_session_expected_v1", `{${base},"p_session_id":"${S}"}`],
    ["session_close", { request_id: REQUEST, session_id: S, counted_minor: 5600, difference_reason: "counting_error" },
      "counter_board_session_close_v1",
      `{${base},"p_request_id":"${REQUEST}","p_session_id":"${S}","p_counted_minor":5600,"p_denominations":null,"p_difference_reason":"counting_error"}`],
    ["day_close", { request_id: REQUEST, business_date: "2026-12-18" }, "counter_board_day_close_v1",
      `{${base},"p_request_id":"${REQUEST}","p_business_date":"2026-12-18"}`],
    ["day_report", { day_close_id: S }, "counter_board_day_report_v1", `{${base},"p_day_close_id":"${S}"}`],
  ] as const) {
    const d = deps(await lease(), { status: 200, text: '{"session_id":"s"}' });
    const res = await handle(post(command(op, args)), d.deps);
    assertEquals((await res.json()).ok, true, op);
    assertEquals([d.restCalls[0].fn, d.restCalls[0].body], [fn, body], op);
  }
  for (const [op, spec] of Object.entries(COMMANDS)) {
    if (spec.fn.includes("session") || spec.fn.includes("day_") || spec.fn.includes("cash_entry")) {
      assertEquals(spec.fn.startsWith("counter_board_"), true, op);
    }
  }
});

Deno.test("a session command of the wrong form is refused before the database (#4457)", async () => {
  const S = "88888888-8888-4888-8888-888888888888";
  for (const [op, args] of [
    ["session", { till_id: TILL }],
    ["session_open", { request_id: REQUEST, float_minor: -1 }],
    ["session_open", { request_id: REQUEST, float_minor: 100, denominations: { "0": 1 } }],
    ["session_open", { request_id: REQUEST, float_minor: 100, denominations: [100] }],
    ["session_open", { request_id: REQUEST, float_minor: 100, till_id: TILL }],
    ["cash_entry", { request_id: REQUEST, session_id: S, kind: "refund", amount_minor: 100, reason: "change" }],
    ["cash_entry", { request_id: REQUEST, session_id: S, kind: "paid_in", amount_minor: 0, reason: "change" }],
    ["cash_entry", { request_id: REQUEST, session_id: S, kind: "paid_in", amount_minor: 100, reason: "Not A Code" }],
    ["cash_entry", { request_id: REQUEST, kind: "paid_in", amount_minor: 100, reason: "change" }],
    ["session_expected", { session_id: "not-a-uuid" }],
    ["session_close", { request_id: REQUEST, session_id: S, counted_minor: 1.5 }],
    ["day_close", { request_id: REQUEST }],
    ["day_close", { request_id: REQUEST, business_date: "18.12.2026" }],
    ["day_report", {}],
  ] as const) {
    const d = deps(await lease());
    const res = await handle(post(command(op, args)), d.deps);
    assertEquals([(await res.json()).reason, d.rpcCalls.length, d.restCalls.length], ["protocol_unsupported", 0, 0], `${op} ${JSON.stringify(args)}`);
  }
});

Deno.test("a session write whose answer was lost, or whose request id is held elsewhere, is uncertain; a read is refused (#4457)", async () => {
  const S = "88888888-8888-4888-8888-888888888888";
  const writes = [
    command("session_open", { request_id: REQUEST, float_minor: 0 }),
    command("cash_entry", { request_id: REQUEST, session_id: S, kind: "paid_in", amount_minor: 100, reason: "change" }),
    command("session_close", { request_id: REQUEST, session_id: S, counted_minor: 0 }),
    command("day_close", { request_id: REQUEST, business_date: "2026-12-18" }),
  ];
  for (const w of writes) {
    for (const rest of [new Error("timeout"), { status: 503, text: "" }, { status: 400, text: '{"code":"DKG31"}' }]) {
      const d = deps(await lease(), rest);
      assertEquals((await (await handle(post(w), d.deps)).json()).reason, "uncertain", `${w} ${JSON.stringify(rest)}`);
    }
    // the answer names the request it is for, so the board takes only its own attempt's answer
    const d = deps(await lease(), { status: 200, text: '{"session_id":"s"}' });
    assertEquals((await (await handle(post(w), d.deps)).json()).result.scope.request_id, REQUEST, w);
  }
  const d = deps(await lease(), { status: 400, text: '{"code":"XX000"}' });
  assertEquals((await (await handle(post(command("session")), d.deps)).json()).reason, "refused");
  const closed = deps(await lease(), { status: 400, text: '{"code":"DKL12","details":"{\\"reason\\": \\"closed\\"}"}' });
  assertEquals(await (await handle(post(command("session_close", { request_id: REQUEST, session_id: S, counted_minor: 0 })), closed.deps)).json(),
    { ok: false, reason: "refused", code: "DKL12", detail: '{"reason": "closed"}' });
});
