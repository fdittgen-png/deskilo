// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sign-in round trip with the database and the token endpoint played:
// who may start it, that nothing opens without an OAuth application, that
// the redirect is checked against the state in Vault, that tokens go to
// Vault and never into an answer, and that a refused refresh expires the
// connection.
import { assert, assertEquals } from "jsr:@std/assert@1";
import { type Deps, handle, MAX_BODY_BYTES } from "./index.ts";
import { guard } from "../_shared/serve.ts";
import { bodyLimitCases } from "../_shared/testing/body_limit_cases.ts";

const WS = "11111111-1111-4111-8111-111111111111";
const SITE = "22222222-2222-4222-8222-222222222222";
const CONN = "33333333-3333-4333-8333-333333333333";

type Call = { as: string; fn: string; args: Record<string, unknown> };

function world(
  opts: {
    configured?: boolean;
    allowed?: boolean;
    token?: (body: URLSearchParams) => Response;
    target?: string;
    /** The company the Pennylane token reaches (`GET /me`). */
    pennylaneCompany?: number;
    api?: (url: URL) => Response | null;
    /** The company the connection was made for, if it was. */
    heldTenant?: string;
  } = {},
) {
  const target = opts.target ?? "pennylane_api";
  const calls: Call[] = [];
  const vault: Record<string, string> = {};
  let leaseHolder = "";
  let state: Record<string, unknown> = { status: "pending" };
  let manages = true;
  const answer = (as: string) => ({
    rpc: (fn: string, args: Record<string, unknown>) => {
      calls.push({ as, fn, args });
      if (!manages && fn.endsWith("_manageable_v1")) {
        return Promise.resolve({ data: null, error: { code: "42501" } });
      }
      if (
        fn === "open_accounting_connection_v1" ||
        fn === "accounting_connection_manageable_v1" ||
        fn === "open_hmrc_connection_v1" ||
        fn === "hmrc_connection_manageable_v1"
      ) {
        return Promise.resolve(
          opts.allowed === false ? { data: null, error: { code: "42501" } } : {
            data: {
              id: CONN,
              target_id: target,
              auth_kind: "oauth2",
              status: "pending",
            },
            error: null,
          },
        );
      }
      if (fn === "accounting_connection_target_v1") {
        return Promise.resolve({ data: target, error: null });
      }
      if (fn === "accounting_credentials_resolved") {
        return Promise.resolve({
          data: {
            id: CONN,
            target_id: target,
            auth_kind: "oauth2",
            revoked: false,
            remote_tenant_id: opts.heldTenant ?? "",
            secrets: { ...vault },
          },
          error: null,
        });
      }
      if (fn === "is_eu_country") {
        calls.push({ as, fn: `eu:${args.p_code}`, args });
        return Promise.resolve({ data: args.p_code === "IE", error: null });
      }
      // The refresh lease (0648): one holder at a time.
      if (fn === "claim_accounting_refresh_lease") {
        const free = !leaseHolder || leaseHolder === args.p_holder;
        if (free) leaseHolder = String(args.p_holder);
        return Promise.resolve({ data: free, error: null });
      }
      if (fn === "release_accounting_refresh_lease") {
        if (leaseHolder === args.p_holder) leaseHolder = "";
        return Promise.resolve({ data: null, error: null });
      }
      if (
        fn === "set_accounting_credentials" ||
        fn === "set_accounting_credentials_leased"
      ) {
        for (
          const [k, v] of Object.entries(
            args.p_secrets as Record<string, string>,
          )
        ) {
          if (v) vault[k] = v;
          else delete vault[k];
        }
        state = { ...state, ...(args.p_patch as Record<string, unknown>) };
        return Promise.resolve({ data: { id: CONN }, error: null });
      }
      return Promise.resolve({ data: null, error: { code: "42883" } });
    },
  });
  const deps: Deps = {
    userOf: (authorization: string) =>
      Promise.resolve(authorization === "Bearer someone-else" ? "user-2" : "user-1"),
    caller: () => ({
      ...answer("caller"),
      // The sign-in reads no table.
      from: () => ({
        select: () => ({
          in: () => Promise.resolve({ data: null, error: { code: "42501" } }),
        }),
      }),
    }),
    service: () => answer("service"),
    env: (name) =>
      opts.configured === false ? undefined : ({
        [`ACCOUNTING_${target.toUpperCase()}_CLIENT_ID`]: "app-id",
        [`ACCOUNTING_${target.toUpperCase()}_CLIENT_SECRET`]: "app-secret",
        HMRC_ENVIRONMENT: "sandbox",
        DESKILO_APP_URL: "https://app.test/deskilo/",
      } as Record<string, string>)[name],
    redirectUri: "https://x.test/functions/v1/accounting-connect",
    fetcher:
      ((url: string | URL | Request, init?: RequestInit) =>
        Promise.resolve(
          opts.api?.(new URL(String(url))) ??
            (target === "pennylane_api" && String(url).endsWith("/me")
              ? new Response(
                JSON.stringify({ company: { id: opts.pennylaneCompany ?? 7 } }),
              )
              : opts.token
              ? opts.token(new URLSearchParams(String(init?.body)))
              : new Response(
                JSON.stringify({
                  access_token: "AT-secret",
                  refresh_token: "RT-secret",
                  expires_in: 60,
                }),
              )),
        )) as typeof fetch,
    now: () => new Date("2026-10-25T10:00:00Z"),
  };
  return {
    deps,
    calls,
    vault,
    state: () => state,
    /** Another signed-in person: one who may not manage the connection. */
    stranger: () => {
      manages = false;
    },
  };
}

const post = (body: unknown, auth = "Bearer user-token") =>
  new Request("https://x.test/functions/v1/accounting-connect", {
    method: "POST",
    headers: { Authorization: auth, "content-type": "application/json" },
    body: JSON.stringify(body),
  });

const start = {
  action: "authorize",
  workspace_id: WS,
  issuer_site_id: SITE,
  target_id: "pennylane_api",
  display_name: "Pennylane",
};

/** #3906 — the target's redirect, as the browser follows it: on to the
 * app's page, which completes the sign-in with the person's session. */
async function redirect(
  url: string,
  deps: Deps,
  auth = "Bearer user-token",
): Promise<Response> {
  const res = await handle(new Request(url), deps);
  if (res.status !== 302) return res;
  const location = res.headers.get("Location")!;
  const prefix = "https://app.test/deskilo/#/accounting/connected?";
  assert(location.startsWith(prefix), location);
  const query = new URLSearchParams(location.slice(prefix.length));
  return handle(
    post({ action: "complete", ...Object.fromEntries(query) }, auth),
    deps,
  );
}

/** Counts the code exchanges the target is asked for. */
function countExchanges(deps: Deps): () => number {
  const base = deps.fetcher!;
  let n = 0;
  deps.fetcher = ((url: string | URL | Request, init?: RequestInit) => {
    if (String(init?.body ?? "").includes("authorization_code")) n++;
    return base(url, init);
  }) as typeof fetch;
  return () => n;
}

async function signIn(w: ReturnType<typeof world>): Promise<string> {
  const res = await handle(post(start), w.deps);
  assertEquals(res.status, 200);
  const url = new URL((await res.json()).authorize_url);
  return url.searchParams.get("state")!;
}

Deno.test("authorize opens the connection as the caller and keeps the state in Vault", async () => {
  const w = world();
  const state = await signIn(w);
  const open = w.calls.find((c) => c.fn === "open_accounting_connection_v1")!;
  assertEquals(open.as, "caller");
  assertEquals(open.args.p_auth_kind, "oauth2");
  assertEquals(state, `${CONN}.${w.vault.oauth_state}`);
  assertEquals(w.vault.oauth_state_at, "2026-10-25T10:00:00.000Z");
});

Deno.test("no OAuth application on this server: nothing is opened", async () => {
  const w = world({ configured: false });
  const res = await handle(post(start), w.deps);
  assertEquals(res.status, 503);
  assertEquals(await res.json(), { error: "oauth_not_configured" });
  assertEquals(w.calls.length, 0);
});

Deno.test("a caller the database refuses opens nothing and learns nothing", async () => {
  const w = world({ allowed: false });
  const res = await handle(post(start), w.deps);
  assertEquals(res.status, 403);
  assertEquals(Object.keys(w.vault).length, 0);
});

Deno.test("the redirect exchanges the code, stores the tokens in Vault and answers no token", async () => {
  const w = world();
  const state = await signIn(w);
  const exchanges = countExchanges(w.deps);
  const res = await redirect(`https://x.test/functions/v1/accounting-connect?code=C0DE&state=${state}`, w.deps);
  assertEquals(res.status, 200);
  assertEquals(exchanges(), 1);
  const text = await res.text();
  assert(!text.includes("secret"));
  assertEquals(w.vault, {
    access_token: "AT-secret",
    refresh_token: "RT-secret",
  });
  assertEquals(w.state().status, "connected");
  assertEquals(w.state().token_expires_at, "2026-10-25T10:01:00.000Z");
});

Deno.test("a redirect with another state is refused before any exchange", async () => {
  const w = world();
  await signIn(w);
  let exchanged = false;
  w.deps.fetcher = (() => {
    exchanged = true;
    return Promise.resolve(new Response("{}"));
  }) as typeof fetch;
  const res = await handle(
    post({ action: "complete", code: "C", state: `${CONN}.forged` }),
    w.deps,
  );
  assertEquals(res.status, 400);
  assertEquals(await res.json(), { error: "state_invalid" });
  assert(!exchanged);
  assertEquals(w.state().status, "pending");
  assertEquals(w.vault.oauth_state, undefined, "a wrong state from the person who may manage it spends the sign-in");
});

Deno.test("a stale state is refused before any exchange, and spent", async () => {
  const w = world();
  const state = await signIn(w);
  let exchanged = false;
  w.deps.fetcher = (() => {
    exchanged = true;
    return Promise.resolve(new Response("{}"));
  }) as typeof fetch;
  w.deps.now = () => new Date("2026-10-25T10:11:00Z");
  const res = await handle(post({ action: "complete", code: "C", state }), w.deps);
  assertEquals(res.status, 400);
  assertEquals(await res.json(), { error: "state_expired" });
  assert(!exchanged);
  assertEquals(w.vault, {});
  assertEquals(w.state().status, "pending");
});

Deno.test("a refused exchange leaves the connection in error, said, and spends the state", async () => {
  const w = world({
    token: () =>
      new Response(JSON.stringify({ error: "invalid_grant" }), { status: 400 }),
  });
  const state = await signIn(w);
  const res = await redirect(`https://x.test/functions/v1/accounting-connect?code=C&state=${state}`, w.deps);
  assertEquals(res.status, 502);
  assertEquals(w.state(), { status: "error", status_detail: "invalid_grant" });
  assertEquals(w.vault.oauth_state, undefined);
});

Deno.test("a refused refresh expires the connection and forgets its tokens", async () => {
  const w = world({
    token: (body) =>
      body.get("grant_type") === "refresh_token"
        ? new Response(JSON.stringify({ error: "invalid_grant" }), {
          status: 400,
        })
        : new Response(
          JSON.stringify({ access_token: "AT", refresh_token: "RT" }),
        ),
  });
  const state = await signIn(w);
  await redirect(`https://x.test/functions/v1/accounting-connect?code=C&state=${state}`, w.deps);
  const res = await handle(
    post({ action: "refresh", connection_id: CONN }),
    w.deps,
  );
  assertEquals(await res.json(), { status: "expired" });
  assertEquals(w.vault, {});
  assertEquals(w.state().status, "expired");
  assertEquals(
    w.calls.find((c) => c.fn === "accounting_connection_manageable_v1")!.as,
    "caller",
  );
});

Deno.test("a refused refresh after a concurrent rotation keeps the connection (single-use refresh tokens)", async () => {
  let rotate: () => void = () => {};
  const w = world({
    token: (body) => {
      if (body.get("grant_type") !== "refresh_token") {
        return new Response(
          JSON.stringify({ access_token: "AT", refresh_token: "RT" }),
        );
      }
      // Another request spent the refresh token and stored the next pair first.
      rotate();
      return new Response(JSON.stringify({ error: "invalid_grant" }), {
        status: 400,
      });
    },
  });
  rotate = () => {
    w.vault.access_token = "AT-NEWER";
    w.vault.refresh_token = "RT-NEWER";
  };
  const state = await signIn(w);
  await redirect(`https://x.test/functions/v1/accounting-connect?code=C&state=${state}`, w.deps);
  const res = await handle(
    post({ action: "refresh", connection_id: CONN }),
    w.deps,
  );
  assertEquals(await res.json(), { status: "connected" });
  assertEquals(
    w.vault.refresh_token,
    "RT-NEWER",
    "the newer pair is not overwritten",
  );
  assertEquals(w.state().status, "connected");
});

Deno.test("two concurrent refreshes call the provider once; the loser takes the winner's pair (lease)", async () => {
  let refreshCalls = 0;
  const spent = new Set<string>();
  const w = world({
    token: (body) => {
      if (body.get("grant_type") !== "refresh_token") {
        return new Response(
          JSON.stringify({ access_token: "AT", refresh_token: "RT" }),
        );
      }
      refreshCalls++;
      const used = body.get("refresh_token") ?? "";
      if (spent.has(used)) {
        return new Response(JSON.stringify({ error: "invalid_grant" }), {
          status: 400,
        });
      }
      spent.add(used);
      return new Response(
        JSON.stringify({ access_token: "AT-2", refresh_token: "RT-2" }),
      );
    },
  });
  w.deps.sleep = () => new Promise((r) => setTimeout(r, 0));
  const state = await signIn(w);
  await redirect(`https://x.test/functions/v1/accounting-connect?code=C&state=${state}`, w.deps);
  const [a, b] = await Promise.all([
    handle(post({ action: "refresh", connection_id: CONN }), w.deps),
    handle(post({ action: "refresh", connection_id: CONN }), w.deps),
  ]);
  assertEquals([await a.json(), await b.json()], [{ status: "connected" }, {
    status: "connected",
  }]);
  assertEquals(refreshCalls, 1, "the single-use token is spent once");
  assertEquals(w.vault.refresh_token, "RT-2");
  assertEquals(w.state().status, "connected");
});

Deno.test("a lease that is never free is busy, not expired, and nothing is spent", async () => {
  let refreshCalls = 0;
  const w = world({
    token: (body) => {
      if (body.get("grant_type") === "refresh_token") refreshCalls++;
      return new Response(
        JSON.stringify({ access_token: "AT", refresh_token: "RT" }),
      );
    },
  });
  w.deps.sleep = () => Promise.resolve();
  const state = await signIn(w);
  await redirect(`https://x.test/functions/v1/accounting-connect?code=C&state=${state}`, w.deps);
  const real = w.deps.service;
  w.deps.service = () => ({
    rpc: (fn, args) =>
      fn === "claim_accounting_refresh_lease"
        ? Promise.resolve({ data: false, error: null })
        : real().rpc(fn, args),
  });
  const res = await handle(
    post({ action: "refresh", connection_id: CONN }),
    w.deps,
  );
  assertEquals(res.status, 503);
  assertEquals(refreshCalls, 0);
  assertEquals(w.state().status, "connected");
  assertEquals(w.vault.refresh_token, "RT");
});

Deno.test("HMRC connects and refreshes through its own doors, on its own hosts, with the client in the form body", async () => {
  const bodies: URLSearchParams[] = [];
  const w = world({
    target: "hmrc_mtd",
    token: (body) => {
      bodies.push(body);
      return new Response(
        JSON.stringify({
          access_token: "AT",
          refresh_token: "RT",
          expires_in: 14400,
        }),
      );
    },
  });
  const res = await handle(
    post({
      action: "authorize",
      workspace_id: WS,
      issuer_site_id: SITE,
      target_id: "hmrc_mtd",
      display_name: "HMRC",
    }),
    w.deps,
  );
  const out = await res.json();
  assert(
    String(out.authorize_url).startsWith(
      "https://test-www.tax.service.gov.uk/oauth/authorize?",
    ),
  );
  assert(
    !String(out.authorize_url).includes("app-secret"),
    "the secret is never in the sign-in URL",
  );
  assertEquals(
    w.calls.filter((c) => c.fn.startsWith("open_")).map((c) =>
      `${c.as}:${c.fn}`
    ),
    ["caller:open_hmrc_connection_v1"],
  );
  const state = new URL(out.authorize_url).searchParams.get("state")!;
  await redirect(`https://x.test/functions/v1/accounting-connect?code=C&state=${state}`, w.deps);
  assertEquals(bodies[0].get("client_secret"), "app-secret");
  const refreshed = await handle(
    post({ action: "refresh", connection_id: CONN }),
    w.deps,
  );
  assertEquals(await refreshed.json(), { status: "connected" });
  assert(
    w.calls.some((c) =>
      c.fn === "hmrc_connection_manageable_v1" && c.as === "caller"
    ),
  );
  assert(
    !w.calls.some((c) => c.fn === "accounting_connection_manageable_v1"),
    "never the accounting door for HMRC",
  );
});

Deno.test("a refresh that outlived its lease writes nothing and is busy, not expired", async () => {
  const w = world({
    token: (body) =>
      body.get("grant_type") === "refresh_token"
        ? new Response(
          JSON.stringify({ access_token: "AT-late", refresh_token: "RT-late" }),
        )
        : new Response(
          JSON.stringify({ access_token: "AT", refresh_token: "RT" }),
        ),
  });
  const state = await signIn(w);
  await redirect(`https://x.test/functions/v1/accounting-connect?code=C&state=${state}`, w.deps);
  const real = w.deps.service;
  w.deps.service = () => ({
    rpc: (fn, args) =>
      fn === "set_accounting_credentials_leased"
        ? Promise.resolve({ data: null, error: { code: "55P03" } })
        : real().rpc(fn, args),
  });
  const res = await handle(
    post({ action: "refresh", connection_id: CONN }),
    w.deps,
  );
  assertEquals(res.status, 503);
  assertEquals(
    w.vault.refresh_token,
    "RT",
    "the late pair was refused by the database",
  );
  assertEquals(w.state().status, "connected");
});

Deno.test("a delegated token, no token, a bad body and an unknown action are refused", async () => {
  const w = world();
  const claims = btoa(JSON.stringify({ client_id: "assistant" }));
  assertEquals(
    (await handle(post(start, `Bearer x.${claims}.y`), w.deps)).status,
    403,
  );
  assertEquals((await handle(post(start, ""), w.deps)).status, 401);
  const bad = new Request("https://x.test/f", {
    method: "POST",
    headers: { Authorization: "Bearer t" },
    body: "[",
  });
  assertEquals((await handle(bad, w.deps)).status, 400);
  assertEquals((await handle(post({ action: "delete" }), w.deps)).status, 400);
  assertEquals(
    (await handle(post({ ...start, target_id: "xero" }), w.deps)).status,
    400,
  );
  assertEquals(w.calls.length, 0);
});

Deno.test("a QuickBooks company without custom transaction numbers is refused at the sign-in, the preference named", async () => {
  const realmCalls: string[] = [];
  const w = world({
    target: "quickbooks_online_us",
    api: (url) => {
      if (!url.pathname.startsWith("/v3/company/")) return null;
      realmCalls.push(url.pathname);
      return url.pathname.endsWith("/preferences")
        ? Response.json({
          Preferences: { SalesFormsPrefs: { CustomTxnNumbers: false } },
        })
        : Response.json({ CompanyInfo: { Country: "US" } });
    },
  });
  const res = await handle(
    post({ ...start, target_id: "quickbooks_online_us" }),
    w.deps,
  );
  const state = new URL((await res.json()).authorize_url).searchParams.get(
    "state",
  )!;
  const back = await redirect(`https://x.test/functions/v1/accounting-connect?code=C0DE&state=${state}&realmId=9130350000000001`, w.deps);
  assertEquals(back.status, 409);
  assertEquals(realmCalls, [
    "/v3/company/9130350000000001/companyinfo/9130350000000001",
    "/v3/company/9130350000000001/preferences",
  ]);
  assertEquals(w.state().status, "error");
  assert(
    String(w.state().status_detail).includes("Custom transaction numbers"),
  );
  assertEquals(
    w.vault.access_token,
    undefined,
    "no token is kept for a refused company",
  );
});

/** A Xero sign-in: the token names its authorisation event, the connections
 * list two organisations of which that event added one. */
function xeroWorld(heldTenant?: string, target = "xero_gb", country = "GB") {
  const event = "e-42";
  const access = `h.${
    btoa(JSON.stringify({ authentication_event_id: event })).replace(/=+$/, "")
  }.s`;
  const xeroCalls: string[] = [];
  const w = world({
    target,
    heldTenant,
    token: () =>
      Response.json({
        access_token: access,
        refresh_token: "RT-secret",
        expires_in: 1800,
      }),
    api: (url) => {
      if (url.host !== "api.xero.com") return null;
      xeroCalls.push(url.pathname);
      if (url.pathname === "/connections") {
        return Response.json([
          {
            authEventId: "e-1",
            tenantId: "t-earlier",
            tenantType: "ORGANISATION",
          },
          { authEventId: event, tenantId: "t-new", tenantType: "ORGANISATION" },
        ]);
      }
      if (url.pathname.endsWith("/Organisation")) {
        return Response.json({
          Organisations: [{ CountryCode: country, BaseCurrency: "EUR" }],
        });
      }
      return Response.json({ TaxRates: [], Accounts: [] });
    },
  });
  return { w, xeroCalls };
}

const xeroCallback = async (
  w: ReturnType<typeof world>,
  target = "xero_gb",
) => {
  const res = await handle(post({ ...start, target_id: target }), w.deps);
  const state = new URL((await res.json()).authorize_url).searchParams.get(
    "state",
  )!;
  return redirect(`https://x.test/functions/v1/accounting-connect?code=C0DE&state=${state}`, w.deps);
};

Deno.test("a Xero sign-in binds the one organisation it authorised and checks it before connecting", async () => {
  const { w, xeroCalls } = xeroWorld();
  const back = await xeroCallback(w);
  assertEquals(back.status, 200);
  assertEquals(w.state().remote_tenant_id, "t-new");
  assertEquals(w.state().status, "connected");
  assertEquals(xeroCalls, [
    "/connections",
    "/api.xro/2.0/Organisation",
    "/api.xro/2.0/TaxRates",
    "/api.xro/2.0/Accounts",
  ]);
});

Deno.test("a Xero connection signed in again to another organisation is refused, its company kept", async () => {
  const { w } = xeroWorld("t-earlier");
  const back = await xeroCallback(w);
  assertEquals(back.status, 409);
  assertEquals(w.state().status, "error");
  assert(String(w.state().status_detail).includes("another company"));
  assertEquals(w.state().remote_tenant_id, undefined);
  assertEquals(
    w.vault.access_token,
    undefined,
    "no token is kept for a refused company",
  );
});

Deno.test("the EU target asks the tax reference: an Irish organisation connects, a British one is refused", async () => {
  const ie = xeroWorld(undefined, "xero_eu", "IE");
  assertEquals((await xeroCallback(ie.w, "xero_eu")).status, 200);
  assertEquals(ie.w.state().status, "connected");
  const asked = ie.w.calls.find((c) => c.fn === "eu:IE")!;
  assertEquals(asked.as, "service");
  const gb = xeroWorld(undefined, "xero_eu", "GB");
  assertEquals((await xeroCallback(gb.w, "xero_eu")).status, 409);
  assert(String(gb.w.state().status_detail).includes("an EU member state"));
  assert(gb.w.calls.some((c) => c.fn === "eu:GB"));
});

/** A Sage sign-in: the token reaches [businesses]; the business is in
 * [country]. */
function sageWorld(businesses: string[], country = "GB") {
  const sageCalls: string[] = [];
  const w = world({
    target: "sage_business_cloud_gb",
    token: () =>
      Response.json({
        access_token: "SAGE-AT",
        refresh_token: "RT-secret",
        expires_in: 300,
      }),
    api: (url) => {
      if (url.host !== "api.accounting.sage.com") return null;
      sageCalls.push(url.pathname);
      if (url.pathname === "/v3.1/businesses") {
        return Response.json({
          $items: businesses.map((id) => ({ id })),
          $next: null,
        });
      }
      if (url.pathname.startsWith("/v3.1/businesses/")) {
        return Response.json({ id: businesses[0], country: { id: country } });
      }
      if (url.pathname === "/v3.1/financial_settings") {
        return Response.json({ base_currency: { id: "GBP" } });
      }
      return Response.json({ $items: [], $next: null });
    },
  });
  return { w, sageCalls };
}

Deno.test("a Sage sign-in binds the one business it reaches and checks it before connecting", async () => {
  const { w, sageCalls } = sageWorld(["b-1"]);
  const back = await xeroCallback(w, "sage_business_cloud_gb");
  assertEquals(back.status, 200);
  assertEquals(w.state().remote_tenant_id, "b-1");
  assertEquals(w.state().status, "connected");
  assertEquals(sageCalls, [
    "/v3.1/businesses",
    "/v3.1/businesses/b-1",
    "/v3.1/financial_settings",
    "/v3.1/tax_rates",
    "/v3.1/ledger_accounts",
    "/v3.1/bank_accounts",
  ]);
});

Deno.test("a Sage sign-in reaching several businesses, or one in another country, connects nothing", async () => {
  const several = sageWorld(["b-1", "b-2"]);
  assertEquals(
    (await xeroCallback(several.w, "sage_business_cloud_gb")).status,
    409,
  );
  assert(String(several.w.state().status_detail).includes("2 businesses"));
  assertEquals(
    several.w.vault.access_token,
    undefined,
    "no token is kept for a refused sign-in",
  );
  const ie = sageWorld(["b-1"], "IE");
  assertEquals(
    (await xeroCallback(ie.w, "sage_business_cloud_gb")).status,
    409,
  );
  assert(String(ie.w.state().status_detail).includes("is in IE"));
});

Deno.test("a Pennylane sign-in records the company its token reaches, and one signed in again to another is refused", async () => {
  const w = world({ pennylaneCompany: 7 });
  await redirect(`https://x.test/functions/v1/accounting-connect?code=C&state=${await signIn(
        w,
      )}`, w.deps);
  assertEquals(w.state().remote_tenant_id, "7");
  const again = world({ pennylaneCompany: 8, heldTenant: "7" });
  const res = await redirect(`https://x.test/functions/v1/accounting-connect?code=C&state=${await signIn(
        again,
      )}`, again.deps);
  assertEquals(res.status, 409);
  assertEquals(again.state().status, "error");
});

// #3906 — the sign-in is completed inside the signed-in app.

Deno.test("the target's redirect goes on to the app's page with the code and the state, and stores and calls nothing", async () => {
  const w = world();
  const state = await signIn(w);
  const before = w.calls.length;
  let called = false;
  w.deps.fetcher = (() => {
    called = true;
    return Promise.resolve(new Response("{}"));
  }) as typeof fetch;
  const res = await handle(
    new Request(
      `https://x.test/functions/v1/accounting-connect?code=C0DE&state=${state}&realmId=42&other=x`,
    ),
    w.deps,
  );
  assertEquals(res.status, 302);
  const location = new URL(res.headers.get("Location")!.replace("#/", ""));
  assertEquals(location.origin + location.pathname, "https://app.test/deskilo/accounting/connected");
  assertEquals(Object.fromEntries(location.searchParams), {
    code: "C0DE",
    state,
    tenant: "42",
  });
  assertEquals(res.headers.get("Referrer-Policy"), "no-referrer");
  assertEquals(w.calls.length, before);
  assert(!called);
  assertEquals(w.state().status, "pending");
});

Deno.test("a server with no app address does not pass a sign-in on", async () => {
  const w = world();
  const state = await signIn(w);
  const env = w.deps.env;
  w.deps.env = (name) => name === "DESKILO_APP_URL" ? undefined : env(name);
  const res = await handle(
    new Request(`https://x.test/functions/v1/accounting-connect?code=C&state=${state}`),
    w.deps,
  );
  assertEquals(res.status, 503);
});

Deno.test("only a person who may manage the connection completes its sign-in; the state is spent", async () => {
  const w = world();
  const state = await signIn(w);
  let exchanged = false;
  w.deps.fetcher = (() => {
    exchanged = true;
    return Promise.resolve(new Response("{}"));
  }) as typeof fetch;
  w.stranger();
  const res = await redirect(
    `https://x.test/functions/v1/accounting-connect?code=C&state=${state}`,
    w.deps,
    "Bearer someone-else",
  );
  assertEquals(res.status, 403);
  assert(!exchanged);
  assertEquals(w.vault.oauth_state, undefined);
  assertEquals(w.state().status, "pending");
});

Deno.test("a completed sign-in cannot be completed again", async () => {
  const w = world();
  const state = await signIn(w);
  const url = `https://x.test/functions/v1/accounting-connect?code=C&state=${state}`;
  assertEquals((await redirect(url, w.deps)).status, 200);
  assertEquals(w.state().status, "connected");
  const again = await redirect(url, w.deps);
  assertEquals(again.status, 400);
  assertEquals(await again.json(), { error: "state_invalid" });
});

Deno.test("completing needs a session and a well-formed state", async () => {
  const w = world();
  await signIn(w);
  const none = await handle(
    new Request("https://x.test/functions/v1/accounting-connect", {
      method: "POST",
      body: JSON.stringify({ action: "complete", code: "C", state: `${CONN}.x` }),
    }),
    w.deps,
  );
  assertEquals(none.status, 401);
  const bad = await handle(post({ action: "complete", code: "C", state: "nope" }), w.deps);
  assertEquals(bad.status, 400);
});

Deno.test("a sign-in the person declined at the target leaves the connection in error, said", async () => {
  const w = world();
  const state = await signIn(w);
  const res = await redirect(
    `https://x.test/functions/v1/accounting-connect?error=access_denied&state=${state}`,
    w.deps,
  );
  assertEquals(res.status, 400);
  assertEquals(w.state(), { status: "error", status_detail: "access_denied" });
  assertEquals(w.vault.oauth_state, undefined);
});

Deno.test("an assistant's delegated token completes nothing", async () => {
  const w = world();
  const state = await signIn(w);
  const exchanges = countExchanges(w.deps);
  const claims = btoa(JSON.stringify({ client_id: "assistant" }));
  const res = await handle(
    post({ action: "complete", code: "C", state }, `Bearer x.${claims}.y`),
    w.deps,
  );
  assertEquals(res.status, 403);
  assertEquals(exchanges(), 0);
  assertEquals(w.state().status, "pending");
});

Deno.test("a connection whose sign-in was never started completes nothing", async () => {
  const w = world();
  const exchanges = countExchanges(w.deps);
  const res = await handle(
    post({ action: "complete", code: "C", state: `${CONN}.anything` }),
    w.deps,
  );
  assertEquals(res.status, 400);
  assertEquals(await res.json(), { error: "state_invalid" });
  assertEquals(exchanges(), 0);
});

Deno.test("two completions with the same state reach the target once", async () => {
  const w = world();
  const state = await signIn(w);
  const exchanges = countExchanges(w.deps);
  const [a, b] = await Promise.all([
    handle(post({ action: "complete", code: "C", state }), w.deps),
    handle(post({ action: "complete", code: "C", state }), w.deps),
  ]);
  assertEquals([a.status, b.status].sort(), [200, 409]);
  assertEquals(exchanges(), 1);
  assertEquals(w.state().status, "connected");
  const again = await handle(post({ action: "complete", code: "C", state }), w.deps);
  assertEquals(again.status, 400);
  assertEquals(exchanges(), 1);
  assertEquals(w.state().status, "connected", "a later completion does not touch a made connection");
});

Deno.test("a colleague who may manage the connection does not complete another's sign-in", async () => {
  const w = world();
  const state = await signIn(w);
  const exchanges = countExchanges(w.deps);
  const res = await handle(
    post({ action: "complete", code: "C", state }, "Bearer someone-else"),
    w.deps,
  );
  assertEquals(res.status, 403);
  assertEquals(await res.json(), { error: "started_by_someone_else" });
  assertEquals(exchanges(), 0);
  assertEquals(w.vault.oauth_state, undefined);
  assertEquals(w.state().status, "pending");
});

Deno.test("the sign-in records who started it", async () => {
  const w = world();
  await signIn(w);
  assertEquals(w.vault.oauth_state_by, "user-1");
});


// #4412 -- an uncaught error is the envelope: a code and the request id, never the error's own words.
Deno.test("#4412 accounting-connect: a thrown error answers the envelope and no internal message", async () => {
  const saved = console.error;
  console.error = () => {};
  const boom = () => {
    throw new Error("service role key sb_secret_xyz is wrong");
  };
  try {
    const request = post(start);
    request.headers.set("x-request-id", "r-acc");
    const answer = await guard("accounting-connect", (req) =>
      handle(req, {
        caller: boom,
        service: boom,
        userOf: () => Promise.reject(new Error("service role key sb_secret_xyz is wrong")),
        env: (name) =>
          ({
            ACCOUNTING_PENNYLANE_API_CLIENT_ID: "app-id",
            ACCOUNTING_PENNYLANE_API_CLIENT_SECRET: "app-secret",
            DESKILO_APP_URL: "https://app.test/deskilo/",
          } as Record<string, string>)[name],
        redirectUri: "https://x.test/functions/v1/accounting-connect",
      }))(request);
    assertEquals(answer.status, 500);
    const text = await answer.text();
    assertEquals(JSON.parse(text), { error: "internal_error", request_id: "r-acc" });
    assertEquals(/secret|sb_|wrong/i.test(text), false);
  } finally {
    console.error = saved;
  }
});

// #5160 — the body is read no further than its limit, in bytes; a body
// that goes on reaches the authorization (and its database calls).
bodyLimitCases({
  name: "accounting-connect",
  maxBytes: MAX_BODY_BYTES,
  body: start,
  field: "note",
  run: async (req) => {
    const w = world();
    const res = await handle(req, w.deps);
    return { status: res.status, calls: w.calls.length };
  },
});
