// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4454 -- the till board's routes: a claim and a status reach their database function with exactly the board's
// values; another method or action, a query string, a body over its ceiling or not JSON, a value of the wrong form,
// or a source past its budget is refused before the database; a database that fails or answers nothing readable is
// "uncertain", never a refusal the board would believe. The database's own rules are pgTAP 592's.
import { assertEquals } from "jsr:@std/assert@1";
import { budget, handle, MAX_BODY_BYTES, MAX_COMMAND_BYTES, MAX_SOURCES, sourceOf } from "./handler.ts";

const DEVICE = "11111111-1111-4111-8111-111111111111";
const HASH = "ab".repeat(32);
const REQUEST = "22222222-2222-4222-8222-222222222222";
type Args = Record<string, unknown>;

function db(answer: unknown = { ok: true, status: "pending_approval" }, error: { message: string } | null = null) {
  const calls: { fn: string; args: Args }[] = [];
  return {
    calls,
    deps: {
      rpc: (fn: string, args: Args) => {
        calls.push({ fn, args });
        return Promise.resolve({ data: answer, error });
      },
      allow: () => true,
    },
  };
}

const post = (body: unknown, url = "http://x/embedded-till") =>
  new Request(url, { method: "POST", body: typeof body === "string" ? body : JSON.stringify(body) });

const claim = {
  action: "enrollment.claim",
  code: "ABCD-EFGH-JKMN",
  device_id: DEVICE,
  secret_hash: HASH,
  firmware: "a7e83a3",
  protocol: "v1",
  claim_request_id: REQUEST,
};

Deno.test("a claim reaches the claim function with the board's values, and its answer comes back", async () => {
  const d = db();
  const res = await handle(post(claim), d.deps);
  assertEquals(await res.json(), { ok: true, status: "pending_approval" });
  assertEquals(d.calls, [{
    fn: "till_terminal_claim_v1",
    args: {
      p_code: "ABCD-EFGH-JKMN",
      p_device_id: DEVICE,
      p_secret_hash: HASH,
      p_firmware: "a7e83a3",
      p_protocol: "v1",
      p_claim_request_id: REQUEST,
    },
  }]);
});

Deno.test("a board naming its protocol as {major, minor} enrolls as v1 (#4452)", async () => {
  const d = db({ ok: true, status: "pending_approval" });
  const res = await handle(post({ ...claim, protocol: { major: 1, minor: 2 } }), d.deps);
  assertEquals(await res.json(), { ok: true, status: "pending_approval" });
  assertEquals(d.calls[0].args.p_protocol, "v1");
});

// #4734 -- a board without a keypad asks for the code given for it, with its secret and its QR's value
const offer = {
  action: "enrollment.offer",
  device_id: DEVICE,
  secret: HASH,
  nonce: "0123456789abcdef0123456789abcdef",
  firmware: "a7e83a3",
  protocol: "v1",
  claim_request_id: REQUEST,
};

Deno.test("an offer reaches the board's own claim function with its secret and its QR's value (#4734)", async () => {
  const d = db({ ok: true, status: "pending_approval" });
  const res = await handle(post(offer), d.deps);
  assertEquals(await res.json(), { ok: true, status: "pending_approval" });
  assertEquals(d.calls, [{
    fn: "till_terminal_claim_offered_v1",
    args: {
      p_device_id: DEVICE,
      p_secret: HASH,
      p_offer_nonce: "0123456789abcdef0123456789abcdef",
      p_firmware: "a7e83a3",
      p_protocol: "v1",
      p_claim_request_id: REQUEST,
    },
  }]);
});

Deno.test("an offer that proves nothing, or speaks another protocol, is refused before the database (#4734)", async () => {
  for (const [body, status, reason] of [
    [{ ...offer, secret: "short" }, 400, "pair_proof_invalid"],
    [{ ...offer, nonce: "0123" }, 400, "pair_proof_invalid"],
    [{ ...offer, nonce: "0123456789ABCDEF0123456789ABCDEF" }, 400, "pair_proof_invalid"],
    [{ ...offer, device_id: "not-a-uuid" }, 400, "pair_proof_invalid"],
    [{ ...offer, claim_request_id: undefined }, 400, "pair_proof_invalid"],
    [{ ...offer, protocol: "v2" }, 400, "protocol_unsupported"],
  ] as const) {
    const d = db();
    const res = await handle(post(body), d.deps);
    assertEquals([res.status, (await res.json()).reason, d.calls.length], [status, reason, 0]);
  }
});

Deno.test("a board asks within a budget of its own, which its id alone cannot spend (#4734)", async () => {
  const seen: string[] = [];
  const d = db({ ok: true, status: "none" });
  // every source has budget left; the budget of this board and secret is spent
  const allow = (key: string) => {
    seen.push(key);
    return !key.startsWith("offer:");
  };
  const res = await handle(post(offer), { ...d.deps, allow });
  assertEquals([res.status, (await res.json()).reason, d.calls.length], [429, "rate_limited", 0]);
  const own = seen.find((k) => k.startsWith(`offer:${DEVICE}:`));
  assertEquals(own !== undefined && !own.includes(HASH), true, "the key names the board and a hash of its secret, never the secret");
  // the same board id with another secret counts on another budget
  seen.length = 0;
  await handle(post({ ...offer, secret: "f".repeat(64) }), { ...d.deps, allow });
  assertEquals(seen.some((k) => k.startsWith(`offer:${DEVICE}:`) && k !== own), true);
});

Deno.test("a status reaches the status function, the database's refusal comes back as it is", async () => {
  const d = db({ ok: false, reason: "device_revoked" });
  const res = await handle(post({ action: "enrollment.status", device_id: DEVICE, secret: HASH }), d.deps);
  assertEquals([res.status, await res.json()], [200, { ok: false, reason: "device_revoked" }]);
  assertEquals(d.calls[0], { fn: "till_terminal_status_v1", args: { p_device_id: DEVICE, p_secret: HASH } });
  // #5257: a board that names the firmware it runs has it passed on
  await handle(post({ action: "enrollment.status", device_id: DEVICE, secret: HASH, firmware: "1.6.0" }), d.deps);
  assertEquals(d.calls[1].args, { p_device_id: DEVICE, p_secret: HASH, p_firmware: "1.6.0" });
});

Deno.test("a price tag reads its one item through the tag function, with its own proof only (#4472)", async () => {
  const item = { ok: true, item: { name: "Espresso", price_minor: 250, currency: "EUR" } };
  const d = db(item);
  const res = await handle(post({ action: "tag.read", device_id: DEVICE, secret: HASH }), d.deps);
  assertEquals([res.status, await res.json()], [200, item]);
  assertEquals(d.calls[0], { fn: "till_terminal_tag_v1", args: { p_device_id: DEVICE, p_secret: HASH } });
});

Deno.test("a seat display reads its one place through the seat function, with its own proof only (#4473)", async () => {
  const place = { ok: true, place: { kind: "seat", id: DEVICE, name: "Window seat", workspace_id: REQUEST }, now: null, next: { from: "14:00", to: "15:00" } };
  const d = db(place);
  const res = await handle(post({ action: "seat.read", device_id: DEVICE, secret: HASH }), d.deps);
  assertEquals([res.status, await res.json()], [200, place]);
  assertEquals(d.calls[0], { fn: "till_terminal_seat_v1", args: { p_device_id: DEVICE, p_secret: HASH } });
});

Deno.test("a kiosk reads its level through the kiosk function, with its own proof only (#4761)", async () => {
  const level = {
    ok: true, more: false,
    level: { id: DEVICE, name: "Ground", workspace_id: REQUEST },
    places: [{ kind: "seat", id: DEVICE, name: "Window seat", now: { from: "09:00", to: "12:00" }, next: null }],
  };
  const d = db(level);
  const res = await handle(post({ action: "kiosk.read", device_id: DEVICE, secret: HASH }), d.deps);
  assertEquals([res.status, await res.json()], [200, level]);
  assertEquals(d.calls[0], { fn: "till_terminal_kiosk_v1", args: { p_device_id: DEVICE, p_secret: HASH } });
});

Deno.test("what is not a board's request is refused before the database", async () => {
  const cases: [Request, number, string][] = [
    [new Request("http://x", { method: "GET" }), 405, "protocol_unsupported"],
    [post({ ...claim, action: "receipt.finalize" }), 400, "protocol_unsupported"],
    [post({ ...claim, action: undefined }), 400, "protocol_unsupported"],
    [post(claim, "http://x/embedded-till?code=ABCD"), 400, "protocol_unsupported"],
    [post("not json"), 400, "protocol_unsupported"],
    [post("[1,2]"), 400, "protocol_unsupported"],
    [post({ ...claim, protocol: "two" }), 400, "protocol_unsupported"],
    [post({ ...claim, protocol: "v2" }), 400, "protocol_unsupported"],
    [post({ ...claim, protocol: { major: 2, minor: 0 } }), 400, "protocol_unsupported"],
    [post({ ...claim, device_id: "not-a-uuid" }), 400, "pair_proof_invalid"],
    [post({ ...claim, secret_hash: "AB".repeat(32) }), 400, "pair_proof_invalid"],
    [post({ ...claim, code: "x".repeat(40) }), 400, "pair_proof_invalid"],
    [post({ ...claim, firmware: "with space" }), 400, "pair_proof_invalid"],
    [post({ ...claim, claim_request_id: 7 }), 400, "pair_proof_invalid"],
    [post({ action: "enrollment.status", device_id: DEVICE, secret: "short" }), 400, "pair_proof_invalid"],
    [post({ action: "enrollment.status", device_id: DEVICE, secret: HASH, firmware: "two words" }), 400, "pair_proof_invalid"],
    [post({ action: "enrollment.status", device_id: DEVICE, secret: HASH, firmware: null }), 400, "pair_proof_invalid"],
    [post({ action: "tag.read", device_id: "not-a-uuid", secret: HASH }), 400, "pair_proof_invalid"],
    [post({ action: "seat.read", device_id: DEVICE, secret: "short" }), 400, "pair_proof_invalid"],
    [post({ action: "kiosk.read", device_id: "not-a-uuid", secret: HASH }), 400, "pair_proof_invalid"],
  ];
  for (const [req, status, reason] of cases) {
    const d = db();
    const res = await handle(req, d.deps);
    assertEquals([res.status, (await res.json()).reason, d.calls.length], [status, reason, 0], req.url);
  }
});

Deno.test("a board reports the payment it keeps, or none; anything else is no report (#4455)", async () => {
  const pending = { request_id: REQUEST, receipt_id: DEVICE, amount_minor: "9007199254740993", currency: "EUR" };
  let d = db({ ok: true });
  let res = await handle(post({ action: "pending.report", device_id: DEVICE, secret: HASH, pending }), d.deps);
  assertEquals([res.status, (await res.json()).ok], [200, true]);
  assertEquals(d.calls, [{ fn: "till_terminal_pending_report_v1", args: { p_device_id: DEVICE, p_secret: HASH, p_pending: pending } }]);
  d = db({ ok: true });
  await handle(post({ action: "pending.report", device_id: DEVICE, secret: HASH, pending: null }), d.deps);
  assertEquals(d.calls[0].args.p_pending, null, "none kept");
  for (const bad of [{ ...pending, amount_minor: 12.5 }, { ...pending, currency: "eur" }, { ...pending, request_id: "x" }, "pending"]) {
    d = db({ ok: true });
    res = await handle(post({ action: "pending.report", device_id: DEVICE, secret: HASH, pending: bad }), d.deps);
    assertEquals([res.status, (await res.json()).reason, d.calls.length], [400, "protocol_unsupported", 0], JSON.stringify(bad));
  }
  d = db({ ok: true });
  res = await handle(post({ action: "pending.report", device_id: DEVICE, secret: "x", pending: null }), d.deps);
  assertEquals([res.status, (await res.json()).reason, d.calls.length], [400, "pair_proof_invalid", 0]);
});

Deno.test("the largest body passes and one byte more is refused", async () => {
  const base = JSON.stringify({ ...claim, pad: "" });
  const exact = JSON.stringify({ ...claim, pad: "x".repeat(MAX_BODY_BYTES - base.length) });
  assertEquals(exact.length, MAX_BODY_BYTES);
  const d = db();
  assertEquals((await handle(post(exact), d.deps)).status, 200);
  const over = JSON.stringify({ ...claim, pad: "x".repeat(MAX_BODY_BYTES - base.length + 1) });
  const res = await handle(post(over), d.deps);
  assertEquals([res.status, (await res.json()).reason], [413, "payload_too_large"]);
});

Deno.test("invalid UTF-8 is no request", async () => {
  const d = db();
  const res = await handle(new Request("http://x", { method: "POST", body: new Uint8Array([0x7b, 0xff, 0x7d]) }), d.deps);
  assertEquals([res.status, d.calls.length], [400, 0]);
});

Deno.test("a source past its budget is refused for the rest of the minute", async () => {
  let t = 0;
  const allow = budget(2, () => t);
  assertEquals([allow("a"), allow("a"), allow("a"), allow("b")], [true, true, false, true]);
  t = 60_000;
  assertEquals(allow("a"), true);
  const d = db();
  const res = await handle(post(claim), { ...d.deps, allow: () => false });
  assertEquals([res.status, (await res.json()).reason, d.calls.length], [429, "rate_limited", 0]);
});

Deno.test("a database that fails or answers nothing readable is uncertain, not a refusal", async () => {
  for (const d of [db(null, { message: "connection reset" }), db("text"), db({ status: "paired" })]) {
    const res = await handle(post(claim), d.deps);
    assertEquals([res.status, await res.json()], [503, { ok: false, reason: "uncertain" }]);
  }
});

Deno.test("a delegated token is refused before anything", async () => {
  const d = db();
  const token = ["x", btoa(JSON.stringify({ client_id: "assistant" })), "y"].join(".");
  const res = await handle(
    new Request("http://x", { method: "POST", body: JSON.stringify(claim), headers: { Authorization: `Bearer ${token}` } }),
    d.deps,
  );
  assertEquals([res.status, d.calls.length], [403, 0]);
});

Deno.test("the budget counts the hop the proxy appended, not one the caller wrote first", () => {
  const req = new Request("http://x", { method: "POST", headers: { "x-forwarded-for": "6.6.6.6, 203.0.113.9" } });
  assertEquals(sourceOf(req), "203.0.113.9");
});

Deno.test("a flood of new sources never shuts out a new board", () => {
  let t = 0;
  const allow = budget(1, () => t);
  assertEquals([allow("a"), allow("a")], [true, false]);
  for (let i = 0; i < MAX_SOURCES; i++) allow(`s${i}`);
  assertEquals(allow("board"), true, "a new source is let in while every slot holds a live minute: the oldest goes");
  assertEquals(allow("board"), false, "and its own budget still counts");
  t = 60_000;
  assertEquals(allow("board"), true, "a new minute is a new budget");
});

Deno.test("a body that declares more than the ceiling is not read", async () => {
  const d = db();
  const res = await handle(
    new Request("http://x", { method: "POST", body: "{}", headers: { "content-length": String(MAX_COMMAND_BYTES + 1) } }),
    d.deps,
  );
  assertEquals([res.status, d.calls.length], [413, 0]);
});
