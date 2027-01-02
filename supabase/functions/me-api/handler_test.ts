// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The service without a database: what a request may look like, what of it reaches the function of the database, and how an
// answer, a refusal or an outage leaves the service.
import { assertEquals } from "jsr:@std/assert@1";
import type { Operation } from "./contract.ts";
import { type Deps, handle, type Signed } from "./handler.ts";
import { operations as real, READS_AT_ONCE } from "./operations.g.ts";
import { ownDoor } from "./own.ts";

const uuid = { type: "uuid", required: true } as const, when = { type: "datetime", required: true } as const, id = "11111111-2222-4333-8444-555555555555";
const own = (id: string, method: string, path: string, more: Partial<Operation> = {}): Operation => ({ id, method, path: "/v1" + path, for: ["own"], input: {}, own: { rpc: id.replace(".", "_") }, ...more });
/** Operations of the forms the contract has. */
const operations: Record<string, Operation> = Object.fromEntries([
  own("calendar.list", "GET", "/calendar", {
    input: { from: when, to: when, limit: { type: "integer", min: 1, max: 500 } },
    page: true,
    for: ["own", "apps"],
    own: { rpc: "me_calendar_v1", args: { p_from: "from", p_to: "to", p_after_at: "cursor.at?", p_after_key: "cursor.key?", p_limit: "limit?" } },
  }),
  own("meetings.get", "GET", "/meetings/{id}", { input: { id: uuid }, own: { rpc: "me_meeting_v1", args: { p_meeting: "id" } } }),
  own("meetings.create", "POST", "/meetings", {
    input: { title: { type: "text", maxLength: 200, required: true }, starts_at: when, ends_at: when },
    own: { rpc: "me_meeting_save_v2", args: { p_request: "$key", p_title: "title", p_starts_at: "starts_at", p_ends_at: "ends_at" } },
    write: "once",
    status: 201,
  }),
  own("people.block", "PUT", "/blocked-people/{id}", { input: { id: uuid }, own: { rpc: "block_account", args: { p_user: "id" } }, write: "again" }),
  own("people.blocked", "GET", "/blocked-people"),
  own("feedback.list", "GET", "/business-feedback", { input: { ids: { type: "uuid", list: 2, required: true } }, own: { rpc: "workspace_feedback_of", args: { p_ids: "ids" } } }),
  own("availability.get", "GET", "/availability", { own: { rpc: "my_contact_availability", value: "available" } }),
  own("profile.photo.get", "GET", "/profile/photo", { own: { picture: "photo" } }),
  own("conversations.read", "POST", "/conversations/{id}/read", { input: { id: uuid }, own: { rpc: "mark_read", args: { p_id: "id" } }, write: "again" }),
  own("inquiries.messages", "GET", "/inquiries/{id}/messages", { input: { id: uuid }, page: true, own: { rpc: "inquiry_messages", args: { p_inquiry: "id" }, page: { size: 50, from: { at: "created_at", id: "id" } } } }),
  own("conversations.requests", "GET", "/conversations/requests"),
  own("conversations.get", "GET", "/conversations/{id}", { input: { id: uuid } }),
  { id: "freebusy.get", method: "GET", path: "/v1/freebusy", for: ["apps"], input: { from: when, to: when }, scope: "freebusy.read" } as Operation,
].map((o) => [o.id, o]));

type Ask = { token?: string | null; json?: unknown; body?: string; headers?: Record<string, string> };
/** The service in front of a database that answers [status] and [answer]; 0 is no answer at all. */
function service(status = 200, answer: unknown = { items: [], next: null }, more: Partial<Deps> = {}) {
  const sent: { url: string; headers: Headers; body: Record<string, unknown> }[] = [];
  const database = ((url: string, init: RequestInit) => {
    sent.push({ url, headers: new Headers(init.headers), body: JSON.parse(String(init.body)) });
    if (status === 0) return Promise.reject(new TypeError("no network"));
    return Promise.resolve(new Response(status === 204 ? null : JSON.stringify(answer), { status }));
  }) as unknown as typeof fetch;
  const person = ownDoor({ rest: "https://x.test/rest/v1", anonKey: "anon", fetch: database });
  const deps: Deps = { operations, now: () => 0, discovery: () => Promise.resolve({ service: "deskilo-me" }), person, ...more };
  const ask = async (method: string, path: string, { token = "t", json, body = json === undefined ? undefined : JSON.stringify(json), headers = {} }: Ask = {}) => {
    const h = { ...(token ? { Authorization: `Bearer ${token}` } : {}), ...(body ? { "Content-Type": "application/json" } : {}), ...headers };
    const r = await handle(new Request(`https://x.test/functions/v1/me-api${path}`, { method, body, headers: h }), deps), text = await r.text();
    return { status: r.status, headers: r.headers, json: text ? JSON.parse(text) : null };
  };
  return { sent, ask };
}
const week = "from=2027-03-01T00:00:00Z&to=2027-03-08T00:00:00Z", key = { "Idempotency-Key": id };

Deno.test("the person's own token reaches the function, only the fields that were given, and its answer comes back as it is", async () => {
  const said = { schema_version: 1, items: [{ id: 1 }], next: { at: "2027-03-02", key: "k" } }, { sent, ask } = service(200, said);
  const r = await ask("GET", `/v1/calendar?${week}`), more = (next: unknown) => `cursor=${encodeURIComponent(JSON.stringify(next))}`;
  assertEquals(sent[0].url, "https://x.test/rest/v1/rpc/me_calendar_v1");
  assertEquals([sent[0].headers.get("authorization"), sent[0].headers.get("apikey")], ["Bearer t", "anon"]);
  assertEquals([sent[0].body, r.json], [{ p_from: "2027-03-01T00:00:00Z", p_to: "2027-03-08T00:00:00Z" }, said]);
  await ask("GET", `/v1/calendar?${week}&${more(r.json.next)}`);
  assertEquals([sent[1].body.p_after_at, sent[1].body.p_after_key], ["2027-03-02", "k"]);
  // where another list goes on, or half of it, would be read as "from the start"
  for (const wrong of [r.json.next, { at: "2027-03-02" }, { at: "2027-03-02", id: 7 }, []]) assertEquals((await ask("GET", `/v1/inquiries/${id}/messages?${more(wrong)}`)).json.field, "cursor");
  assertEquals([r.headers.get("cache-control"), r.headers.get("access-control-allow-origin")], ["no-store", "*"]);
});

Deno.test("whoever looks around in a made-up business is nobody here: the mark of a visit is not passed on, and without a session nothing is asked", async () => {
  const { sent, ask } = service(), visit = { "x-deskilo-look": `${id}/owner/${id}` };
  await ask("GET", `/v1/calendar?${week}`, { headers: visit });
  assertEquals([sent.length, sent[0].headers.get("x-deskilo-look"), sent[0].headers.get("authorization")], [1, null, "Bearer t"]);
  const r = await ask("GET", `/v1/calendar?${week}`, { token: null, headers: visit });
  assertEquals([r.status, r.json.code, sent.length], [401, "not_signed_in", 1]);
});

Deno.test("an app of somebody else gets one word for the next page, which names its list", async () => {
  const heard: unknown[] = [];
  const app: Signed = { connect: () => Promise.resolve({ status: 200 }), call: (_, args) => Promise.resolve({ status: 200, body: { items: [], next: { at: "2027-03-02", key: `k${heard.push(args.cursor)}` } } }) };
  const { ask } = service(200, null, { apps: { from: () => Promise.resolve(app) } }), signed = { headers: { "Signature-Input": "x" } };
  const { next } = (await ask("GET", `/v1/calendar?${week}`, signed)).json;
  await ask("GET", `/v1/calendar?${week}&cursor=${next}`, signed);
  assertEquals([typeof next, heard], ["string", [undefined, { at: "2027-03-02", key: "k1" }]]);
  assertEquals((await ask("GET", `/v1/calendar?${week}&cursor=${btoa('["people.list",{"at":"x"}]')}`, signed)).json.field, "cursor");
  assertEquals((await ask("POST", "/v1/reads", { ...signed, json: { reads: ["/v1/calendar"] } })).json.code, "no_such_operation");
});

Deno.test("a list of ids in an address is parted by commas", async () => {
  const { sent, ask } = service(200, {}), of = (ids: string) => ask("GET", `/v1/business-feedback?ids=${ids}`);
  assertEquals([(await of(`${id},${id}`)).status, sent[0].body], [200, { p_ids: [id, id] }]);
  for (const wrong of ["", `${id},`, `${id},x`, `${id},${id},${id}`]) assertEquals((await of(wrong)).json.field, "ids");
});

Deno.test("reads travel together, each with its own answer or its own refusal", async () => {
  const { sent, ask } = service(200, []);
  const r = await ask("POST", "/v1/reads", { json: { reads: ["/v1/blocked-people", "/v1/meetings/7", "/v1/members", "/v1/profile/photo", `/v1/calendar?${week}`] } });
  assertEquals(r.json.answers.map((a: Record<string, unknown>) => a.code ?? a.body), [{ items: [], next: null }, "bad_request", "no_such_operation", "no_such_operation", { items: [], next: null }]);
  assertEquals(sent.map((s) => [s.url.split("/").at(-1), s.headers.get("authorization")]), [["people_blocked", "Bearer t"], ["me_calendar_v1", "Bearer t"]]);
  const refused = await service(400, { code: "DKN04", message: "no such meeting" }).ask("POST", "/v1/reads", { json: { reads: [`/v1/meetings/${id}`] } });
  assertEquals([refused.status, refused.json.answers], [200, [{ status: 404, code: "refused", rule: "DKN04", message: "no such meeting" }]]);
  const nothing = await service(204).ask("POST", "/v1/reads", { json: { reads: [`/v1/meetings/${id}`] } });
  assertEquals(nothing.json.answers, [{ status: 204, body: null }]);
  const one = "/v1/blocked-people", wrong: [Ask, string, string?][] = [
    [{ token: null, json: { reads: [one] } }, "not_signed_in"],
    [{ json: { reads: [one] }, headers: key }, "bad_request", "Idempotency-Key"],
    [{ json: { reads: [] } }, "bad_request", "reads"],
    [{ json: { reads: Array(READS_AT_ONCE + 1).fill(one) } }, "bad_request", "reads"],
    [{ json: { reads: ["https://y.test/v1/blocked-people"] } }, "bad_request", "reads"],
    [{ json: { reads: [one], who: "x" } }, "bad_request", "reads"],
  ];
  for (const [asked, code, field] of wrong) {
    const { code: c, field: f } = (await ask("POST", "/v1/reads", asked)).json;
    assertEquals([c, f], [code, field]);
  }
});

Deno.test("one read the database holds too long is an outage for itself: the others arrive, each in its place", async () => {
  // two answer at once, the third not before it is given up
  const database = ((url: string, init: RequestInit) =>
    url.endsWith("/people_blocked")
      ? new Promise<Response>((_, gone) => init.signal!.addEventListener("abort", () => gone(init.signal!.reason)))
      : Promise.resolve(Response.json({ items: ["here"], next: null }))) as unknown as typeof fetch;
  const person = ownDoor({ rest: "https://x.test/rest/v1", anonKey: "anon", fetch: database });
  const { ask } = service(200, {}, { person, readMs: 30 });
  const r = await ask("POST", "/v1/reads", { json: { reads: [`/v1/calendar?${week}`, "/v1/blocked-people", `/v1/meetings/${id}`] } });
  assertEquals([r.status, r.json.answers.map((a: Record<string, unknown>) => a.code ?? a.status)], [200, [200, "server_error", 200]]);
  // asked again alone it may take longer, and nothing of the others is asked again
  assertEquals((await ask("POST", "/v1/reads", { json: { reads: ["/v1/blocked-people"] } })).json.answers, [{ status: 503, code: "server_error" }]);
});

Deno.test("a failure carries the number its line in the log is found by, and the line names no person", async () => {
  const lines: unknown[][] = [];
  const { person } = { person: ownDoor({ rest: "https://x.test/rest/v1", anonKey: "anon", fetch: (() => Promise.resolve(Response.json({ code: "57014", message: "canceling statement of Dana" }, { status: 500 }))) as unknown as typeof fetch }) };
  const deps: Deps = { operations, now: () => 0, discovery: () => Promise.resolve({}), person, told: (...line) => lines.push(line.filter((_, i) => i !== 3)) };
  const r = await handle(new Request("https://x.test/functions/v1/me-api/v1/blocked-people", { headers: { Authorization: "Bearer t" } }), deps, "r-1");
  assertEquals(await r.json(), { status: 500, code: "server_error", rule: "57014", request_id: "r-1" });
  assertEquals(lines, [["people.blocked", 500, "own", { request_id: "r-1", rule: "57014" }]]);
});

Deno.test("what is malformed never reaches the database", async () => {
  const { sent, ask } = service(), meeting = { title: "Tea", starts_at: "2027-03-01T10:00:00Z", ends_at: "2027-03-01T11:00:00Z" };
  const wrong: [string, string, Ask, number, string, string?][] = [
    ["GET", `/v1/calendar?${week}`, { token: null }, 401, "not_signed_in"],
    ["GET", "/v1/calendar?from=2027-03-01T00:00:00Z", {}, 400, "bad_request", "to"],
    ["GET", `/v1/calendar?${week}&person=x`, {}, 400, "bad_request", "person"],
    ["GET", `/v1/calendar?${week}&from=2027-03-02T00:00:00Z`, {}, 400, "bad_request", "from"],
    ["GET", "/v1/calendar?from=2027-02-30T00:00:00Z&to=2027-03-08T00:00:00Z", {}, 400, "bad_request", "from"],
    ["GET", "/v1/calendar?from=2027-03-01T00:00:00%2B99:99&to=2027-03-08T00:00:00Z", {}, 400, "bad_request", "from"],
    ["GET", "/v1/calendar?from=0000-01-01T00:00:00Z&to=2027-03-08T00:00:00Z", {}, 400, "bad_request", "from"],
    ["GET", `/v1/calendar?${week}&limit=501`, {}, 400, "bad_request", "limit"],
    ["GET", `/v1/calendar?${week}&cursor=abc`, {}, 400, "bad_request", "cursor"],
    ["GET", "/v1/meetings/7", {}, 400, "bad_request", "id"],
    ["GET", "/v1/members", {}, 404, "no_such_operation"],
    ["GET", `/v1/freebusy?${week}`, {}, 404, "no_such_operation"],
    ["PATCH", "/v1/meetings", { json: {} }, 405, "method_not_allowed"],
    ["PUT", `/v1/blocked-people/${id}`, { headers: key }, 400, "bad_request", "Idempotency-Key"],
    ["POST", "/v1/meetings", { json: meeting }, 400, "idempotency_key_required"],
    ["POST", "/v1/meetings", { json: meeting, headers: { "Idempotency-Key": "7" } }, 400, "bad_request", "Idempotency-Key"],
    ["POST", "/v1/meetings", { json: { ...meeting, title: 7 }, headers: key }, 400, "bad_request", "title"],
    ["POST", "/v1/meetings", { json: { ...meeting, title: "a\x00b" }, headers: key }, 400, "bad_request", "body"],
    ["POST", "/v1/meetings", { json: { ...meeting, title: "\ud800" }, headers: key }, 400, "bad_request", "body"],
    ["POST", "/v1/meetings", { body: "{", headers: key }, 400, "bad_request", "body"],
    ["POST", "/v1/meetings", { body: "a=b", headers: { ...key, "Content-Type": "text/plain" } }, 415, "json_only"],
    ["POST", "/v1/meetings", { json: { title: "x".repeat(70_000) }, headers: key }, 413, "too_large"],
    ["GET", `/v1/freebusy?${week}`, { headers: { "Signature-Input": "x" } }, 503, "apps_off"],
  ];
  for (const [method, path, ask1, status, code, field] of wrong) {
    const r = await ask(method, path, ask1);
    assertEquals([method, path, r.status, r.json.code, r.json.field], [method, path, status, code, field]);
  }
  assertEquals(sent.length, 0);
});

Deno.test("a refusal keeps the rule that refused, an outage is said as one", async () => {
  const answers: [number, Record<string, unknown>, number, string, string?][] = [
    [400, { code: "DKN04", message: "no such meeting", details: "gone" }, 404, "refused", "DKN04"],
    [403, { code: "42501", message: "no" }, 403, "refused", "42501"],
    [400, { code: "DK409", message: "changed" }, 409, "changed_meanwhile", "DK409"],
    [400, { code: "DKG07", message: "used" }, 409, "key_reused", "DKG07"],
    [400, { code: "DKK20", message: "elsewhere" }, 422, "refused", "DKK20"],
    [401, { code: "PGRST303", message: "JWT expired" }, 401, "not_signed_in"],
    [404, { code: "PGRST202", message: "no function" }, 503, "update_needed"],
    [500, { code: "57014", message: "timeout" }, 500, "server_error", "57014"],
    [502, { message: "gateway" }, 500, "server_error"],
    [0, {}, 503, "server_error"],
  ];
  for (const [status, said, wanted, code, rule] of answers) {
    const r = await service(status, said).ask("GET", `/v1/meetings/${id}`);
    assertEquals([code, r.status, r.json.code, r.json.rule], [code, wanted, code, rule]);
    assertEquals(r.headers.get("content-type"), "application/problem+json");
  }
  const told = await service(400, { code: "DKN03", message: "on an invoice", details: '{"reason": "on_invoice"}' }).ask("GET", `/v1/meetings/${id}`);
  assertEquals([told.json.message, told.json.details], ["on an invoice", '{"reason": "on_invoice"}']);
  // Postgres quotes the value, or the row, that did not fit
  const quoted = await service(400, { code: "23514", message: "new row violates", details: "Failing row contains (secret)" }).ask("GET", `/v1/meetings/${id}`);
  assertEquals([quoted.json.rule, "message" in quoted.json, "details" in quoted.json], ["23514", false, false]);
});

Deno.test("rows are a list, a single value has a name, and nothing is nothing", async () => {
  assertEquals((await service(200, []).ask("GET", "/v1/blocked-people")).json, { items: [], next: null });
  assertEquals((await service(200, true).ask("GET", "/v1/availability")).json, { available: true });
  assertEquals((await service(204).ask("POST", `/v1/conversations/${id}/read`)).status, 204);
  const rows = Array.from({ length: 50 }, (_, i) => ({ id: `${i}`, created_at: "2027-03-01" }));
  assertEquals((await service(200, rows).ask("GET", `/v1/inquiries/${id}/messages`)).json.next, { at: "2027-03-01", id: "49" });
});

Deno.test("a fixed word beats a named part", async () => {
  const { sent, ask } = service();
  await ask("GET", "/v1/conversations/requests");
  assertEquals(sent[0].url.split("/").at(-1), "conversations_requests");
});

Deno.test("the contract: every part of an address must be given, and no two operations share an address", () => {
  const seen = new Set<string>();
  for (const op of Object.values(real)) {
    for (const [, name] of op.path.matchAll(/\{([a-z_]+)\}/g)) assertEquals([op.id, op.input[name]?.required], [op.id, true]);
    const shape = op.method + op.path.replace(/\{[a-z_]+\}/g, "{}");
    assertEquals([op.id, seen.has(shape)], [op.id, false]);
    seen.add(shape);
  }
});
