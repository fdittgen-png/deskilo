// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Receiving suppliers' invoices, against the fakes of fakes_test.ts.
// The oracle is the deliveries' own table: every document once.
import { assert, assertEquals } from "jsr:@std/assert@1";
import { fromBase64 } from "../send-e-invoice/connectors/common.ts";
import {
  account,
  CLIENT_SECRET,
  CONTENT,
  database,
  FILE,
  flow,
  type Page,
  platform,
  retryMinutes,
  type Row,
  time,
  TOKEN,
  WORDS,
} from "./fakes_test.ts";
import { cii, deflated, Pdf, ublInvoice } from "../_shared/pdf_fixtures_test.ts";
import { ORIGINAL_BYTES } from "../_shared/received_document.ts";
import { type Deps, handle, LEASE_SECONDS, RECEIVE_SECRET_HEADER, serve } from "./index.ts";
import { CALL_TIMEOUT_MS, SEARCH_BYTES } from "./platform.ts";
import { BYTES_A_ROUND, DOCUMENTS_A_ROUND, PAGES_A_ROUND, ROUNDS_UNTIL_GIVEN_UP, RUN_BUDGET_MS } from "./round.ts";

const SECRET = "receive-secret-for-tests";
const SERVICE = "service-credential-for-tests";
/** What no log line, no answer and no stored error may hold. */
const FORBIDDEN = [SECRET, SERVICE, CLIENT_SECRET, TOKEN, WORDS, FILE, CONTENT, "flow-"];

/** Everything written to the console in this file's tests. */
const written: string[] = [];
for (const level of ["log", "info", "warn", "error", "debug"] as const) {
  console[level] = (...parts: unknown[]) => void written.push(parts.map(String).join(" "));
}

type Db = ReturnType<typeof database>;

const deps = (db: Db, fetchFn: typeof fetch, more: Partial<Deps> = {}): Deps => ({
  service: () => ({ rpc: db.rpc }),
  env: (n) => (n === "EINVOICE_RECEIVE_SECRET" ? SECRET : n === "SUPABASE_SERVICE_ROLE_KEY" ? SERVICE : undefined),
  fetch: fetchFn,
  resolve: () => Promise.resolve(["203.0.114.7"]),
  now: () => 0,
  ...more,
});

const request = (headers: Record<string, string> = { [RECEIVE_SECRET_HEADER]: SECRET }) =>
  new Request("http://x", { method: "POST", body: "{}", headers });

/** One run: what it read, after its answer and the stored errors were searched for what is forbidden. */
async function run(db: Db, fetchFn: typeof fetch, more: Partial<Deps> = {}): Promise<Row[]> {
  const res = await handle(request(), deps(db, fetchFn, more));
  const text = await res.text();
  for (const word of FORBIDDEN) assertEquals(text.includes(word), false, `the answer holds ${word}`);
  for (const s of Object.values(db.states)) {
    assert(Object.keys(s.failure ?? {}).every((k) => k === "kind" || k === "status"), "a stored error is a kind and a status");
  }
  assertEquals(res.status, 200);
  return (JSON.parse(text) as { read: Row[] }).read;
}

Deno.test("only the database job's secret or the service credential may run it; nothing is read otherwise", async () => {
  const db = database({ ws1: account("one") });
  const p = platform({ "": { results: [flow("flow-1", 1)] } });
  const refused: Record<string, string>[] = [{}, { [RECEIVE_SECRET_HEADER]: "wrong" }, { Authorization: "Bearer anon-key" }];
  for (const headers of refused) assertEquals((await handle(request(headers), deps(db, p.fetchFn))).status, 401);
  assertEquals((await handle(request({ [RECEIVE_SECRET_HEADER]: "" }), deps(db, p.fetchFn, { env: () => undefined }))).status, 401, "no secret is set");
  assertEquals((await handle(new Request("http://x"), deps(db, p.fetchFn))).status, 405);
  assertEquals([p.searches.length, db.deliveries.size, Object.keys(db.states).length], [0, 0, 0]);
  assertEquals((await handle(request({ Authorization: `Bearer ${SERVICE}` }), deps(db, p.fetchFn))).status, 200);
  assertEquals(db.flows(), ["flow-1"], "an operator's run with the service credential reads");
});

Deno.test("one page: the documents wait with their bytes, and the position is the highest time", async () => {
  const db = database({ ws1: account("one") });
  const p = platform({ "": { results: [flow("flow-1", 3), flow("flow-2", 1)] } }, { "flow-2": `%PDF-1.7 ${CONTENT}` });
  const [read] = await run(db, p.fetchFn);
  assertEquals([read.stored, read.pages, read.complete, read.failure, read.kept], [2, 1, true, null, true]);
  assertEquals(p.searches[0], { where: { flowDirection: ["In"], flowType: ["SupplierInvoice"], ackStatus: "Ok" }, limit: 100 }, "the first search has no updatedAfter");
  assertEquals([db.of("flow-1").p_file_type, db.of("flow-2").p_file_type, db.of("flow-1").p_reason], ["xml", "pdf", null]);
  assertEquals(new TextDecoder().decode(fromBase64(String(db.of("flow-2").p_content))), `%PDF-1.7 ${CONTENT}`);
  assertEquals([db.of("flow-1").p_file_name, db.states.ws1.position], [`${FILE}-flow-1.xml`, time(3)]);
  await run(db, p.fetchFn);
  assertEquals((p.searches[1].where as Row).updatedAfter, "2026-12-03T07:50:00.000Z", "the next search looks ten minutes back");
  assertEquals([p.fetched.length, db.deliveries.size], [2, 2], "a stored flow is not fetched again");
});

Deno.test("two pages: the second is asked with the first one's cursor, a flow on both stands once", async () => {
  const db = database({ ws1: account("one") });
  const p = platform({ "": { results: [flow("flow-1", 1), flow("flow-2", 5)], nextCursor: "c2" }, c2: { results: [flow("flow-2", 5), flow("flow-3", 2)] } });
  const [read] = await run(db, p.fetchFn);
  assertEquals([read.pages, read.stored, read.known, read.complete], [2, 3, 1, true]);
  assertEquals(p.searches.map((s) => s.cursor), [undefined, "c2"]);
  assertEquals([db.flows(), p.fetched.length], [["flow-1", "flow-2", "flow-3"], 3]);
  assertEquals([db.states.ws1.position, db.states.ws1.cursor], [time(5), null]);
});

Deno.test("a crash between storing and moving the position: the page is read again, each document stands once", async () => {
  const db = database({ ws1: account("one") });
  const p = platform({ "": { results: [flow("flow-1", 1), flow("flow-2", 2)] } });
  db.broken.add("einvoice_receive_page_v1");
  const [read] = await run(db, p.fetchFn);
  assertEquals([read.failure, db.flows().length, db.states.ws1.position], [{ kind: "record_failed" }, 2, null]);
  db.broken.clear();
  const [again] = await run(db, p.fetchFn);
  assertEquals([again.stored, again.known, again.complete, p.fetched.length], [0, 2, true, 2]);
  assertEquals(db.states.ws1.position, time(2));
});

Deno.test("results out of order over two pages, a round that ends in between: the position waits for the end, nothing is lost", async () => {
  const db = database({ ws1: account("one") });
  const first = { results: [flow("flow-9", 9)], nextCursor: "c2" };
  await run(db, platform({ "": first, c2: 503 }).fetchFn);
  assertEquals([db.states.ws1.position, db.states.ws1.cursor, db.states.ws1.failure], [null, "c2", { kind: "unreachable", status: 503 }]);
  const up = platform({ "": first, c2: { results: [flow("flow-1", 1)] } });
  await run(db, up.fetchFn);
  assertEquals(up.searches.map((s) => s.cursor), ["c2"], "the search goes on where it stopped");
  assertEquals([db.flows(), db.states.ws1.position], [["flow-1", "flow-9"], time(9)]);
});

Deno.test("an expired cursor: the search starts again from the unchanged position", async () => {
  const db = database({ ws1: account("one") });
  await run(db, platform({ "": { results: [flow("flow-1", 1)] } }).fetchFn);
  Object.assign(db.states.ws1, { cursor: "gone", highest: time(8) });
  const p = platform({ "": { results: [flow("flow-2", 2)] }, gone: 400 });
  const [read] = await run(db, p.fetchFn);
  const after = "2026-12-01T07:50:00.000Z";
  assertEquals(p.searches.map((s) => [s.cursor, (s.where as Row).updatedAfter]), [["gone", after], [undefined, after]]);
  assertEquals([read.complete, db.flows(), db.states.ws1.position], [true, ["flow-1", "flow-2"], time(2)]);
});

Deno.test("another account is read from its beginning", async () => {
  const db = database({ ws1: account("one") });
  await run(db, platform({ "": { results: [flow("flow-9", 9)] } }).fetchFn);
  db.businesses.ws1 = account("two");
  const p = platform({ "": { results: [flow("flow-1", 1)] } });
  await run(db, p.fetchFn);
  assertEquals((p.searches[0].where as Row).updatedAfter, undefined);
  assertEquals([db.flows(), db.states.ws1.position], [["flow-1", "flow-9"], time(1)]);
});

Deno.test("a flow id belongs to its account: another platform names the same one, and both documents stand", async () => {
  const db = database({ ws1: account("one") });
  await run(db, platform({ "": { results: [flow("flow-1", 1)] } }).fetchFn);
  db.businesses.ws1 = account("one", "other.example.test");
  const [read] = await run(db, platform({ "": { results: [flow("flow-1", 2)] } }).fetchFn);
  assertEquals([read.stored, read.known, db.flows()], [1, 0, ["flow-1", "flow-1"]]);
});

Deno.test("one business refused, the next one is read; 429 and a broken connection are retried", async () => {
  const db = database({
    ws1: account("one", "refused.example.test"),
    ws2: account("two"),
    ws3: account("three", "busy.example.test"),
    ws4: account("four", "down.example.test"),
  });
  const good = platform({ "": { results: [flow("flow-1", 1)] } });
  const refused = platform({}, {}, 401);
  const busy = platform({ "": 429 });
  const read = await run(db, ((input: string, init?: RequestInit) => {
    const host = new URL(input).host;
    if (host.startsWith("down")) return Promise.reject(new TypeError(`${WORDS} ${CLIENT_SECRET}`));
    return (host.startsWith("refused") ? refused : host.startsWith("busy") ? busy : good).fetchFn(input, init);
  }) as typeof fetch);
  assertEquals(read.map((r) => r.failure), [{ kind: "refused", status: 401 }, null, { kind: "unreachable", status: 429 }, { kind: "unreachable" }]);
  assertEquals(db.flows("ws2"), ["flow-1"]);
});

Deno.test("a token refused with 400 is a refused key; a 401 or a 429 on a document ends the read", async () => {
  const db = database({ ws1: account("one") });
  assertEquals((await run(db, platform({}, {}, 400).fetchFn))[0].failure, { kind: "refused", status: 400 });
  for (const [status, kind] of [[401, "refused"], [429, "unreachable"]] as const) {
    const p = platform({ "": { results: [flow("flow-1", 1), flow("flow-2", 2)] } }, { "flow-1": status });
    assertEquals((await run(db, p.fetchFn))[0].failure, { kind, status });
    assertEquals([p.fetched, db.states.ws1.position, db.states.ws1.undelivered], [["flow-1"], null, {}]);
  }
});

Deno.test("a document that never comes whole counts like one the platform fails to give: the others are stored, and the business goes on", async () => {
  const broken = () => {
    throw new TypeError(WORDS);
  };
  const cut = () =>
    new Response(new ReadableStream({ pull: (c) => c.enqueue(new Uint8Array(9)), start: (c) => queueMicrotask(() => c.error(new TypeError(WORDS))) }));
  const late = () => {
    throw new DOMException(WORDS, "TimeoutError");
  };
  const moved = () => new Response(null, { status: 302, headers: { location: "https://elsewhere.example.test" } });
  const cases: Array<[number | (() => Response), Row]> = [
    [broken, { kind: "unreachable" }],
    [cut, { kind: "unreachable" }],
    [late, { kind: "unreachable" }],
    [moved, { kind: "address_refused" }],
    [403, { kind: "unreachable", status: 403 }],
  ];
  for (const [document, failure] of cases) {
    const db = database({ ws1: account("one") });
    const p = platform({ "": { results: [flow("flow-bad", 1), flow("flow-2", 2)] } }, { "flow-bad": document });
    const [read] = await run(db, p.fetchFn);
    assertEquals([read.failure, db.flows(), db.states.ws1.undelivered], [failure, ["flow-2"], { "flow-bad": 1 }]);
    db.states.ws1.undelivered = { "flow-bad": ROUNDS_UNTIL_GIVEN_UP - 1 };
    const [last] = await run(db, p.fetchFn);
    assertEquals([last.failure, last.complete, db.of("flow-bad").p_reason], [null, true, "not_delivered"]);
  }
});

Deno.test("too large whatever it declares, refused for good, empty, of an unknown kind: unreadable, and the round goes on", async () => {
  const db = database({ ws1: account("one") });
  const mega = 1024 * 1024;
  let pulled = 0;
  const endless = () =>
    new Response(new ReadableStream({ pull: (c) => (pulled++, c.enqueue(new Uint8Array(mega))) }), { headers: { "content-length": "12" } });
  const ids = ["flow-1", "flow-2", "flow-3", "flow-4", "flow-5", "flow-6"];
  const p = platform({ "": { results: ids.map((id, i) => flow(id, i + 1)) } }, {
    "flow-1": endless,
    "flow-2": 404,
    "flow-3": () => new Response(null),
    "flow-4": "<!DOCTYPE html><html></html>",
    "flow-5": 410,
  });
  const [read] = await run(db, p.fetchFn);
  assertEquals(ids.map((id) => db.of(id).p_reason), ["too_large", "not_available", "empty", "unknown_type", "not_available", null]);
  assertEquals([db.of("flow-1").p_content, db.of("flow-2").p_content], [null, null]);
  assert(db.of("flow-4").p_content !== null, "the bytes of an unknown kind are kept");
  assert(pulled <= ORIGINAL_BYTES / mega + 2, "the reading stops at the limit");
  assertEquals([read.stored, read.unreadable, read.complete, db.states.ws1.position], [6, 5, true, time(6)]);
});

/** What stands in the table of [flows]: type, reason, and the start of the data beside it. */
const standing = (db: Db, flows: string[]) =>
  flows.map((id) => [db.of(id).p_file_type, db.of(id).p_reason, (db.of(id).p_source_xml as string | null)?.slice(0, 5000) ?? null]);

Deno.test("a PDF waits with the data inside it; without any, the platform is asked once for the XML it made", async () => {
  const db = database({ ws1: account("one") });
  const data = cii(CONTENT);
  const pdf = new Pdf().stream(5, await deflated(data)).end();
  const bare = new Pdf().end();
  const ids = ["flow-1", "flow-2", "flow-3", "flow-4", "flow-5", "flow-6", "flow-7", "flow-8", "flow-9"];
  const documents: Record<string, number | string | (() => Response)> = {
    "flow-1": () => new Response(pdf),
    "flow-2": `<order>${CONTENT}</order>`,
    "converted flow-3": ublInvoice(CONTENT),
    "converted flow-4": () => new Response(pdf),
    "converted flow-5": 404,
    "converted flow-6": 400,
    "converted flow-7": "<order/>",
    "converted flow-8": () => new Response(new Uint8Array(ORIGINAL_BYTES + 1)),
    "converted flow-9": () => new Response(null),
  };
  for (const id of ids.slice(2)) documents[id] = () => new Response(bare);
  const p = platform({ "": { results: ids.map((id, i) => flow(id, i + 1)) } }, documents);
  const [read] = await run(db, p.fetchFn);
  assertEquals(standing(db, ids), [
    ["pdf", null, data],
    ["xml", null, null],
    ["pdf", null, ublInvoice(CONTENT)],
    ...ids.slice(3).map(() => ["pdf", "no_data", null]),
  ]);
  assertEquals([fromBase64(String(db.of("flow-1").p_content)), fromBase64(String(db.of("flow-4").p_content))], [pdf, bare], "the original stays as it came");
  assertEquals([p.converted, read.stored, read.unreadable, read.complete], [ids.slice(2), 9, 6, true]);
  await run(db, p.fetchFn);
  assertEquals([p.fetched.length, p.converted.length], [9, 7], "each is asked for once");
});

Deno.test("while the platform does not say what it made of a PDF, the document is not stored; given up, the PDF is kept", async () => {
  const documents = (converted: number | (() => Response)) => {
    const four = ["flow-1", "flow-2", "flow-3", "flow-4"];
    const files = Object.fromEntries(four.map((id) => [id, () => new Response(new Pdf().end())]));
    return platform({ "": { results: four.map((id) => flow(id, 1)) } }, { ...files, ...Object.fromEntries(four.map((id) => [`converted ${id}`, converted])) });
  };
  const late = () => {
    throw new DOMException(WORDS, "TimeoutError");
  };
  const waits: Array<[number | (() => Response), Row]> = [
    [503, { kind: "unreachable", status: 503 }],
    [403, { kind: "unreachable", status: 403 }],
    [late, { kind: "unreachable" }],
  ];
  for (const [converted, failure] of waits) {
    const db = database({ ws1: account("one") });
    assertEquals((await run(db, documents(converted).fetchFn))[0].failure, failure);
    assertEquals([db.deliveries.size, Object.values(db.states.ws1.undelivered)], [0, [1, 1, 1, 1]], "the platform gave the PDFs: the fault is theirs");
    await run(db, documents(() => new Response(cii("F-1"))).fetchFn);
    assertEquals(standing(db, ["flow-4"]), [["pdf", null, cii("F-1")]]);
  }
  const db = database({ ws1: account("one") });
  for (let round = 1; round < ROUNDS_UNTIL_GIVEN_UP; round++) await run(db, documents(503).fetchFn);
  assertEquals([(await run(db, documents(503).fetchFn))[0].complete, standing(db, ["flow-1", "flow-4"])], [true, [["pdf", "no_data", null], ["pdf", "no_data", null]]]);
  assert(db.of("flow-1").p_content !== null, "a person can still open it");
  const refused = database({ ws1: account("one") });
  assertEquals((await run(refused, documents(401).fetchFn))[0].failure, { kind: "refused", status: 401 });
  assertEquals([refused.deliveries.size, refused.states.ws1.undelivered], [0, {}]);
});

Deno.test("a PDF that stops the function every time is given up like one that is never handed over; the others are stored", async () => {
  const db = database({ ws1: account("one") });
  const pdf = new Pdf().stream(5, await deflated(cii("F-1"))).end();
  const file = () => new Response(pdf);
  db.deadly.add("flow-bad");
  const p = platform({ "": { results: [flow("flow-bad", 1), flow("flow-2", 2), flow("flow-3", 3)] } }, { "flow-bad": file, "flow-2": file });
  for (let round = 1; round <= ROUNDS_UNTIL_GIVEN_UP; round++) {
    const stopped = db.stopped();
    await Promise.race([run(db, p.fetchFn), stopped]);
    assertEquals(db.states.ws1.undelivered, { "flow-bad": round }, "counted before it is read");
    assertEquals(db.flows(), round === 1 ? [] : ["flow-2", "flow-3"], "those that failed before come last");
    db.states.ws1.lease = null; // it runs out
  }
  const [read] = await run(db, p.fetchFn);
  assertEquals([read.complete, read.unreadable, db.states.ws1.undelivered], [true, 1, {}]);
  assertEquals([standing(db, ["flow-bad", "flow-2"]), db.opened.filter((id) => id === "flow-bad").length], [[["pdf", "not_processed", null], ["pdf", null, cii("F-1")]], ROUNDS_UNTIL_GIVEN_UP]);
  assert(db.of("flow-bad").p_content !== null, "a person can still open it");
});

Deno.test("a PDF the round's time cut off is read again by the next round, and that is no failure of the document", async () => {
  const db = database({ ws1: account("one") });
  const pdf = new Pdf().stream(5, await deflated(cii("F-1"))).end();
  const p = platform({ "": { results: [flow("flow-1", 1)] } }, { "flow-1": () => new Response(pdf) });
  const [read] = await run(db, p.fetchFn, { now: () => (db.opened.length > 0 ? RUN_BUDGET_MS : 0) });
  assertEquals([read.complete, read.failure, db.deliveries.size, db.states.ws1.undelivered, p.converted.length], [false, null, 0, {}, 0]);
  assertEquals([(await run(db, p.fetchFn))[0].complete, standing(db, ["flow-1"])], [true, [["pdf", null, cii("F-1")]]]);
});

Deno.test("what was made of a PDF counts to the round's bytes: without room for it the PDF waits for the next round", async () => {
  const db = database({ ws1: account("one") });
  const large = () => new Response(new Pdf().raw(" ".repeat(9 * 1024 * 1024)).end());
  const ids = ["flow-1", "flow-2", "flow-3", "flow-4"];
  const p = platform({ "": { results: ids.map((id) => flow(id, 1)) } }, Object.fromEntries(ids.map((id) => [id, large])));
  assertEquals([(await run(db, p.fetchFn))[0].complete, db.flows(), p.fetched.length, p.converted.length], [false, ids.slice(0, 3), 4, 3]);
  assertEquals([(await run(db, p.fetchFn))[0].complete, db.flows()], [true, ids]);
});

Deno.test("a search answer past its limit, or one without results, is no page: the position does not move", async () => {
  const db = database({ ws1: account("one") });
  for (const results of [[flow("flow-1", 1, { name: "n".repeat(SEARCH_BYTES) })], "none", undefined]) {
    const [read] = await run(db, platform({ "": { results } }).fetchFn);
    assertEquals([read.failure, read.complete], [{ kind: "unreachable" }, false]);
  }
  assertEquals([db.deliveries.size, db.states.ws1.position], [0, null]);
});

Deno.test("odd entries are counted and skipped, an id goes into the address encoded, a file name loses its path", async () => {
  const db = database({ ws1: account("one") });
  const odd = ["", ".", "..", "x".repeat(65), 7, null, "a\x00b", "\u{d800}"].map((id) => flow(id, 1));
  const p = platform({
    "": {
      results: [
        ...odd,
        null,
        flow("flow-out", 1, { flowDirection: "Out" }),
        flow("flow-cdv", 1, { flowType: "CustomerInvoiceLC" }),
        flow("flow-early", 1, { acknowledgement: { status: "Pending" } }),
        flow("../a?b/c", 2, { name: `../../etc/${"é\x07\u{202e}".repeat(200)}.xml` }),
        flow("flow-2", 3, { name: "C:\\dir\\f.xml" }),
        flow("flow-3", 3, { name: 5 }),
        flow("flow-4", 3, { name: "n".repeat(300) }),
      ],
    },
  });
  const [read] = await run(db, p.fetchFn);
  assertEquals([read.skipped, read.stored], [odd.length + 4, 4]);
  assertEquals(p.fetched, ["../a?b/c", "flow-2", "flow-3", "flow-4"], "the id is one part of the path");
  assertEquals(
    ["../a?b/c", "flow-2", "flow-3", "flow-4"].map((id) => db.of(id).p_file_name),
    [`${"é".repeat(200)}.xml`, "f.xml", "", "n".repeat(255)],
  );
});

Deno.test("a time that does not parse, or lies more than a day ahead, does not move the position", async () => {
  const db = database({ ws1: account("one") });
  const changed = (id: string, updatedAt: unknown) => flow(id, 1, { updatedAt });
  const results = [flow("flow-1", 4), changed("flow-2", "2026-12-22T00:00:00Z"), changed("flow-3", "soon"), changed("flow-4", undefined)];
  await run(db, platform({ "": { results } }).fetchFn);
  assertEquals([db.flows().length, db.states.ws1.position, db.of("flow-3").p_flow_updated_at], [4, time(4), null]);
});

Deno.test("the same cursor again, or one that is no cursor, ends the search as unreachable; its documents are stored", async () => {
  for (const next of ["c2", "x".repeat(2001), 7]) {
    const db = database({ ws1: account("one") });
    const p = platform({ "": { results: [flow("flow-1", 1)], nextCursor: "c2" }, c2: { results: [flow("flow-2", 2)], nextCursor: next } });
    const [read] = await run(db, p.fetchFn);
    assertEquals([read.failure, read.complete, p.searches.length], [{ kind: "unreachable" }, false, 2]);
    assertEquals([db.flows(), db.states.ws1.position, db.states.ws1.cursor], [["flow-1", "flow-2"], null, null]);
  }
});

Deno.test("a document that alone keeps failing holds its page until it is given up, and is unreadable then", async () => {
  const db = database({ ws1: account("one") });
  const p = platform(
    { "": { results: [flow("flow-bad", 1), flow("flow-2", 2)], nextCursor: "c2" }, c2: { results: [flow("flow-3", 3)] } },
    { "flow-bad": 503 },
  );
  for (let round = 1; round < ROUNDS_UNTIL_GIVEN_UP; round++) {
    const [read] = await run(db, p.fetchFn);
    assertEquals(read.failure, { kind: "unreachable", status: 503 });
    assertEquals([db.flows(), db.states.ws1.undelivered], [["flow-2"], { "flow-bad": round }], "the other of its page is stored meanwhile");
  }
  const [read] = await run(db, p.fetchFn);
  assertEquals([read.failure, read.complete, db.of("flow-bad").p_reason, db.flows().length], [null, true, "not_delivered", 3]);
  assertEquals(db.states.ws1.undelivered, {});
});

Deno.test("a lone document is asked for during more than a day before it is given up", async () => {
  const db = database({ ws1: account("one") });
  const p = platform({ "": { results: [flow("flow-bad", 1)] } }, { "flow-bad": 503 });
  let last = 0;
  // the schedule comes every hour, and a business is due once the wait after its last failure is over
  for (let hour = 0, due = 0, failures = 0; db.deliveries.size === 0; hour++) {
    if (hour * 60 < due) continue;
    await run(db, p.fetchFn);
    due = hour * 60 + retryMinutes(failures++);
    last = hour;
  }
  assert(last > 24, `given up after ${last} hours`);
});

Deno.test("a platform that hands nothing over gives up no document, however long it lasts", async () => {
  const db = database({ ws1: account("one") });
  const ids = Array.from({ length: 8 }, (_, i) => `flow-${i}`);
  const results = ids.map((id) => flow(id, 1));
  const down = platform({ "": { results } }, Object.fromEntries(ids.map((id) => [id, 500])));
  for (let round = 1; round <= ROUNDS_UNTIL_GIVEN_UP + 2; round++) await run(db, down.fetchFn);
  assertEquals([db.deliveries.size, db.states.ws1.undelivered], [0, {}]);
  await run(db, platform({ "": { results } }).fetchFn);
  assertEquals([...db.deliveries.values()].map((d) => d.p_reason), ids.map(() => null));
});

Deno.test("a redirect and an address that is not public are refused, and nothing is followed", async () => {
  const db = database({ ws1: account("one") });
  let calls = 0;
  const redirecting = (() => {
    calls++;
    return Promise.resolve(new Response(null, { status: 302, headers: { location: "https://elsewhere.example.test" } }));
  }) as typeof fetch;
  assertEquals((await run(db, redirecting))[0].failure, { kind: "address_refused" });
  assertEquals(calls, 1);
  assertEquals((await run(db, redirecting, { resolve: () => Promise.resolve(["10.0.0.1"]) }))[0].failure, { kind: "address_refused" });
  assertEquals(calls, 1, "a private address is not called at all");
});

Deno.test("a round stops at its pages, its documents and the run's time; the next one goes on without a loss", async () => {
  const pages: Record<string, Page> = {};
  for (let i = 0; i <= PAGES_A_ROUND; i++) {
    pages[i ? `c${i}` : ""] = { results: [flow(`flow-${i}`, i + 1)], ...(i < PAGES_A_ROUND ? { nextCursor: `c${i + 1}` } : {}) };
  }
  const db = database({ ws1: account("one") });
  const p = platform(pages);
  assertEquals([(await run(db, p.fetchFn))[0].complete, db.deliveries.size, db.states.ws1.position], [false, PAGES_A_ROUND, null]);
  assertEquals([(await run(db, p.fetchFn))[0].complete, db.deliveries.size, db.states.ws1.position], [true, PAGES_A_ROUND + 1, time(PAGES_A_ROUND + 1)]);

  const many = database({ ws1: account("one") });
  const full = platform({ "": { results: Array.from({ length: DOCUMENTS_A_ROUND + 5 }, (_, i) => flow(`flow-${i}`, 1)) } });
  assertEquals([(await run(many, full.fetchFn))[0].complete, many.deliveries.size, many.states.ws1.position], [false, DOCUMENTS_A_ROUND, null]);
  assertEquals([(await run(many, full.fetchFn))[0].complete, many.deliveries.size], [true, DOCUMENTS_A_ROUND + 5]);

  const heavy = database({ ws1: account("one") });
  const weight = 9 * 1024 * 1024;
  const files = ["flow-1", "flow-2", "flow-3", "flow-4", "flow-5", "flow-6"];
  const large = platform(
    { "": { results: files.map((id) => flow(id, 1)) } },
    Object.fromEntries(files.map((id) => [id, () => new Response("<a/>".padEnd(weight))])),
  );
  assertEquals([(await run(heavy, large.fetchFn))[0].complete, heavy.deliveries.size], [false, 4], "the fifth might not fit");
  assert(4 * weight <= BYTES_A_ROUND && BYTES_A_ROUND < 5 * weight);
  assertEquals([(await run(heavy, large.fetchFn))[0].complete, heavy.flows()], [true, files]);

  const slow = database({ ws1: account("one"), ws2: account("two") });
  const three = platform({ "": { results: [flow("flow-1", 1), flow("flow-2", 2), flow("flow-3", 3)] } });
  // the time is spent once the second document has come
  const read = await run(slow, three.fetchFn, { now: () => (three.fetched.length >= 2 ? RUN_BUDGET_MS : 0) });
  assertEquals([read.length, read[0].stored, read[0].complete, read[0].failure], [1, 2, false, null], "and no other business is claimed");
  assert(LEASE_SECONDS * 1000 >= RUN_BUDGET_MS + 2 * CALL_TIMEOUT_MS, "the lease outlives a round and the call it ends with");
});

Deno.test("a lost lease keeps nothing, and the run says so", async () => {
  const db = database({ ws1: account("one") });
  const p = platform({ "": { results: [flow("flow-1", 1), flow("flow-2", 2)] } }, {
    "flow-1": () => {
      db.states.ws1.lease = "another";
      return new Response("<a/>");
    },
  });
  const [read] = await run(db, p.fetchFn);
  assertEquals([read.kept, db.deliveries.size, p.fetched.length], [false, 0, 1]);
});

Deno.test("a claim the database refuses answers its code and nothing else", async () => {
  const db = database({ ws1: account("one") });
  db.broken.add("einvoice_receive_claim_v1");
  const res = await handle(request(), deps(db, platform({}).fetchFn));
  assertEquals([res.status, await res.json()], [500, { error: "claim_failed", read: [] }]);
});

Deno.test("a thrown error answers the envelope and no internal message", async () => {
  const broken = deps(database({}), platform({}).fetchFn, {
    service: () => {
      throw new Error("the client is not there");
    },
  });
  const answer = await serve(broken)(request({ [RECEIVE_SECRET_HEADER]: SECRET, "x-request-id": "r-receive" }));
  assertEquals([answer.status, await answer.json()], [500, { error: "internal_error", request_id: "r-receive" }]);
});

Deno.test("nothing written to the console in these runs holds a key, a token, a file name, a content or a word of the platform", () => {
  assert(written.length > 0, "the failures were logged");
  for (const line of written) {
    for (const word of FORBIDDEN) assertEquals(line.includes(word), false, `a log line holds ${word}`);
  }
});
