// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Check the connection", asked as the app asks it: the platform's answers are built from its published descriptions
// (superpdp.json, and AFNOR XP Z12-013 Flow Service 1.3.0). Nothing leaves the test.

import { assert, assertEquals } from "jsr:@std/assert@1";
import { ACTIONS } from "./actions/index.ts";
import { check } from "./connectors.ts";
import { checkFrPa } from "./connectors/fr_pa_check.ts";
import { handle } from "./handler.ts";
import { DestinationRefused } from "./connectors/safe_fetch.ts";
import type { TransmissionStore } from "./store.ts";

const PRESET = {
  base_url: "https://api.superpdp.tech/afnor-flow",
  token_url: "https://api.superpdp.tech/oauth2/token",
  client_id: "client-7",
  client_secret: "secret-7",
};
const OTHER = { ...PRESET, base_url: "https://pa.test/flow", token_url: "https://pa.test/token" };
const ME = "https://api.superpdp.tech/v1.beta/companies/me";

/** The company of the account, with every field the description requires. */
const company = (more: Record<string, unknown> = {}) => ({
  id: 7,
  created_at: "2026-09-01T08:00:00Z",
  env: "production",
  number_scheme: "fr_siren",
  number: "303265045",
  formal_name: "Atelier du Port SARL",
  trade_name: "Atelier du Port",
  address: "4 rue du Port",
  postcode: "34120",
  city: "Pezenas",
  country: "FR",
  vat_regime: "",
  has_vat_on_debits: false,
  ...more,
});

type Answer = Response | Error | (() => Promise<Response>);
const token = () => Response.json({ access_token: "token-7", token_type: "Bearer", expires_in: 300 });

/** A platform that answers the token call with [tokenAnswer] and the next one with [answer]; [seen] keeps the calls. */
function platform(answer: Answer, tokenAnswer: Answer = token()) {
  const seen: Array<{ method: string; url: string; authorization: string | null; body: string }> = [];
  const fetchImpl = ((input: string | URL | Request, init?: RequestInit) => {
    seen.push({
      method: init?.method ?? "GET",
      url: String(input),
      authorization: new Headers(init?.headers).get("Authorization"),
      body: String(init?.body ?? ""),
    });
    const next = seen.length === 1 ? tokenAnswer : answer;
    if (next instanceof Error) return Promise.reject(next);
    return next instanceof Response ? Promise.resolve(next) : next();
  }) as typeof fetch;
  return { seen, fetchImpl };
}

/** What the business is: its connection, who asks, and whether a number is its own (or why nobody can say). */
interface Business {
  provider?: string;
  config?: Record<string, string>;
  rights?: string[];
  own?: boolean | null | Error;
}

/** Asks as the app does. Any store call the check has no business making is missing here and would fail the test. */
async function ask(fetchImpl: typeof fetch, business: Business = {}) {
  const compared: string[] = [];
  const store = {
    user: () => Promise.resolve("u1"),
    member: () => Promise.resolve({ id: "m1", status: "active", is_owner: false, is_admin: false }),
    hasPermission: (_: string, right: string) => Promise.resolve((business.rights ?? ["manageIntegrations"]).includes(right)),
    credentials: () => Promise.resolve({ provider: business.provider ?? "fr_pa", config: business.config ?? PRESET }),
    ownCompany: (_: string, number: string) => {
      compared.push(number);
      const own = business.own === undefined ? true : business.own;
      return own instanceof Error ? Promise.reject(own) : Promise.resolve(own);
    },
  } as unknown as TransmissionStore;
  const response = await handle(
    new Request("https://x.test/", {
      method: "POST",
      headers: { Authorization: "Bearer t" },
      body: JSON.stringify({ workspace_id: "w", action: "check_connection" }),
    }),
    { store, fetchImpl },
  );
  return { status: response.status, body: await response.json(), compared };
}

/** The whole answer of a check that failed for [error]. */
const failed = (error: string) => ({
  ok: false, error, company_name: null, company_number: null, live: null, number_matches: null,
});

Deno.test("a good account: the company, that it is live, and that it is this business's", async () => {
  const { seen, fetchImpl } = platform(Response.json(company()));
  const { status, body, compared } = await ask(fetchImpl);
  assertEquals([status, body], [200, {
    ok: true, company_name: "Atelier du Port SARL", company_number: "303265045", live: true, number_matches: true,
  }]);
  assertEquals(seen.map((s) => [s.method, s.url, s.authorization]), [
    ["POST", PRESET.token_url, null],
    ["GET", ME, "Bearer token-7"],
  ]);
  assertEquals(compared, ["303265045"]);
});

Deno.test("a test account says so; its made-up number is compared with nothing", async () => {
  const { fetchImpl } = platform(Response.json(company({ env: "sandbox", number_scheme: "sandbox", number: "000000001" })));
  const { body, compared } = await ask(fetchImpl, { own: false });
  assertEquals([body.ok, body.live, body.number_matches, body.company_number], [true, false, null, "000000001"]);
  assertEquals(compared, []);
});

Deno.test("the number of another company is said, and is no failure", async () => {
  const { body } = await ask(platform(Response.json(company({ number: "404833048" }))).fetchImpl, { own: false });
  assertEquals([body.ok, body.number_matches, body.company_number], [true, false, "404833048"]);
});

Deno.test("nothing to compare with, or a comparison that fails, leaves the number open", async () => {
  for (const own of [null, new Error("down")]) {
    const { body } = await ask(platform(Response.json(company())).fetchImpl, { own });
    assertEquals([body.ok, body.number_matches], [true, null]);
  }
});

Deno.test("refused: the keys at the token, or the token at the company", async () => {
  for (const status of [400, 401, 403]) {
    const { seen, fetchImpl } = platform(Response.json(company()), Response.json({ error: "invalid_client" }, { status }));
    assertEquals((await ask(fetchImpl)).body, failed("access_refused"), String(status));
    assertEquals(seen.length, 1);
  }
  for (const status of [401, 403]) {
    const { body } = await ask(platform(new Response("said by the platform", { status })).fetchImpl);
    assertEquals(body, failed("access_refused"), String(status));
  }
});

Deno.test("not reachable: no connection, an address that is not allowed, a platform that is down or too busy", async () => {
  const down: Answer[] = [
    new TypeError("dns error"),
    new DestinationRefused("destination_not_allowed"),
    new Response("said by the platform", { status: 503 }),
    new Response("", { status: 429 }),
  ];
  for (const answer of down) {
    assertEquals((await ask(platform(answer).fetchImpl)).body, failed("not_reachable"));
  }
  assertEquals((await ask(platform(Response.json(company()), new TypeError("refused")).fetchImpl)).body, failed("not_reachable"));
});

Deno.test("a call that never answers, or whose answer never ends, is given up", async () => {
  const silent = platform(() => new Promise<Response>(() => {}));
  assertEquals(await checkFrPa(PRESET, silent.fetchImpl, 20), { ok: false, reason: "not_reachable" });
  const endless = platform(new Response(new ReadableStream({ start: (c) => c.enqueue(new Uint8Array([123])) })));
  assertEquals(await checkFrPa(PRESET, endless.fetchImpl, 20), { ok: false, reason: "not_reachable" });
});

Deno.test("an unexpected answer: without the fields, no JSON, too long, another status, no token", async () => {
  const strange: Answer[] = [
    Response.json({}),
    Response.json([]),
    Response.json({ formal_name: 7, number: null }),
    new Response("<html>"),
    Response.json(company({ address: "x".repeat(300_000) })),
    new Response("", { status: 404 }),
  ];
  for (const answer of strange) {
    assertEquals((await ask(platform(answer).fetchImpl)).body, failed("unexpected_answer"));
  }
  const { body } = await ask(platform(Response.json(company()), Response.json({ token_type: "Bearer" })).fetchImpl);
  assertEquals(body, failed("unexpected_answer"));
});

Deno.test("a field that is missing is left open, and a name comes as one short line of plain text", async () => {
  const { body } = await ask(platform(Response.json({ formal_name: "", trade_name: "A\n\tB" + "x".repeat(400), number: " 303265045 " })).fetchImpl);
  assertEquals([body.ok, body.live, body.company_number], [true, null, "303265045"]);
  assertEquals([body.company_name.slice(0, 5), body.company_name.length], ["A Bxx", 200]);
});

Deno.test("another platform: a good token and a search it answers, without a company", async () => {
  const { seen, fetchImpl } = platform(Response.json({ results: [{ flowId: "FL-1", name: "facture.xml" }] }));
  const { body, compared } = await ask(fetchImpl, { config: OTHER });
  assertEquals(body, { ok: true, company_name: null, company_number: null, live: null, number_matches: null });
  assertEquals(seen.map((s) => [s.method, s.url]), [["POST", OTHER.token_url], ["POST", "https://pa.test/flow/v1/flows/search"]]);
  assertEquals(JSON.parse(seen[1].body), {
    where: { flowDirection: ["In"], flowType: ["SupplierInvoice"], ackStatus: "Ok" }, limit: 1,
  });
  assertEquals(compared, []);
  assertEquals((await ask(platform(Response.json({ hello: 1 })).fetchImpl, { config: OTHER })).body, failed("unexpected_answer"));
});

Deno.test("an address that only looks like the preset's is another platform", async () => {
  for (const base_url of ["https://api.superpdp.tech.example.test/afnor-flow", "https://example.test/api.superpdp.tech"]) {
    const { seen, fetchImpl } = platform(Response.json({ results: [] }));
    assertEquals((await ask(fetchImpl, { config: { ...PRESET, base_url } })).body.company_name, null);
    assert(seen[1].url.startsWith(base_url + "/v1/flows/search"));
  }
});

Deno.test("only whoever manages the integrations asks", async () => {
  for (const rights of [[], ["issueInvoices"], ["viewFinances"]]) {
    const { seen, fetchImpl } = platform(Response.json(company()));
    assertEquals((await ask(fetchImpl, { rights })).status, 403, rights.join());
    assertEquals(seen, []);
  }
});

Deno.test("without a whole connection, or with a platform that has no check, nothing is called", async () => {
  const { seen, fetchImpl } = platform(Response.json(company()));
  const incomplete = await ask(fetchImpl, { config: { ...PRESET, client_secret: "" } });
  assertEquals([incomplete.status, incomplete.body], [409, { error: "not_configured", missing: ["client_secret"] }]);
  const generic = await ask(fetchImpl, { provider: "generic", config: { endpoint: "https://x.test", auth_value: "t" } });
  assertEquals([generic.status, generic.body], [409, { error: "check_not_supported" }]);
  assertEquals(await check("nobody", PRESET, fetchImpl), null);
  assertEquals(seen, []);
});

Deno.test("no key, token, company or word of the platform stands in a log line", async () => {
  const lines: string[] = [];
  const names = ["log", "info", "warn", "error", "debug"] as const;
  const kept = names.map((n) => console[n]);
  names.forEach((n) => console[n] = (...said: unknown[]) => void lines.push(said.map(String).join(" ")));
  try {
    await ask(platform(Response.json(company())).fetchImpl);
    await ask(platform(Response.json(company())).fetchImpl, { own: new Error("no answer for 303265045") });
    await ask(platform(new Response("said by the platform", { status: 401 })).fetchImpl);
    await ask(platform(new TypeError("token-7 secret-7 https://api.superpdp.tech/?key=secret-7")).fetchImpl);
  } finally {
    names.forEach((n, i) => console[n] = kept[i]);
  }
  assert(lines.length >= 3, lines.join("\n"));
  for (const secret of ["secret-7", "client-7", "token-7", "Atelier", "303265045", "said by the platform"]) {
    assertEquals(lines.filter((l) => l.includes(secret)), [], secret);
  }
});

Deno.test("the check sends nothing, so a test side of a business may ask too", () => {
  assertEquals([ACTIONS.check_connection.live, ACTIONS.check_connection.manage], [false, true]);
});
