// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4557 — an account pays a billing customer's standalone invoices only through a live billing access of that customer
// in that business. Each refusal answers DKC02 before any intent is opened or any provider is called; the member path is
// unchanged; a refusal of the database (an invoice of another customer) is answered with its code.
import { assertEquals } from "jsr:@std/assert@1";
import { handleWith } from "./index.ts";

const WS = "11111111-1111-4111-8111-111111111111";
const OTHER_WS = "99999999-9999-4999-8999-999999999999";
const SUBJECT = "55555555-5555-4555-8555-555555555555";
const OTHER_SUBJECT = "44444444-4444-4444-8444-444444444444";
const ME = "user-1";

type Row = Record<string, unknown>;
type Grant = Row & { workspace_id: string; financial_subject_id: string; principal_user_id: string | null };

const live = (over: Partial<Grant> = {}): Grant => ({
  id: "g-1", workspace_id: WS, financial_subject_id: SUBJECT, principal_user_id: ME,
  purpose: "billing_documents", revoked_at: null, expires_at: "2026-01-01T00:00:00Z", ...over,
});

/** A service client whose member and access reads apply their filters; [failGrants] makes the access read fail. */
// deno-lint-ignore no-explicit-any
function admin(tables: Record<string, Row[]>, read: string[], failGrants = false): any {
  return {
    auth: { getUser: () => Promise.resolve({ data: { user: { id: ME } }, error: null }) },
    from: (table: string) => {
      read.push(table);
      const filters: [string, unknown][] = [];
      const pick = () => {
        if (failGrants && table === "billing_access_grants") return { data: null, error: { message: "down" } };
        // the reads the authorization depends on apply their filters; the rest answer as the other tests' fake does
        const filtered = table === "members" || table === "billing_access_grants";
        const rows = (tables[table] ?? []).filter((r) => !filtered || filters.every(([k, v]) => (r[k] ?? null) === v));
        return { data: rows[0] ?? null, error: null };
      };
      const chain = {
        select: () => chain,
        eq: (k: string, v: unknown) => (filters.push([k, v]), chain),
        is: (k: string, v: unknown) => (filters.push([k, v]), chain),
        maybeSingle: () => Promise.resolve(pick()),
        single: () => Promise.resolve(pick()),
      };
      return chain;
    },
  };
}

const customer = { id: SUBJECT, user_id: null, workspace_id: WS, status: "customer" };
const otherCustomer = { id: OTHER_SUBJECT, user_id: null, workspace_id: WS, status: "customer" };
const business = { environment: "prod", currency_code: "EUR", name: "Kessler Conseil" };
const credentials = { config: { secret_key: "sk_live_x", return_url: "https://r", webhook_secret: "whsec_x" } };

function tables(grants: Grant[], members: Row[] = [customer, otherCustomer]): Record<string, Row[]> {
  return { members, workspaces: [business], payment_credentials: [credentials], billing_access_grants: grants };
}

function order(subject: string, standalone = true): Request {
  return new Request("http://localhost/create-payment-order", {
    method: "POST",
    headers: { Authorization: "Bearer t" },
    body: JSON.stringify({
      workspace_id: WS, member_id: subject, provider: "stripe", amount_cents: 1000,
      request_id: "22222222-2222-4222-8222-222222222222",
      invoice_ids: ["66666666-6666-4666-8666-666666666666"],
      ...(standalone ? { standalone: true } : { period: "2026-10" }),
    }),
  });
}

/** Runs [req]; the database answers the opener with [dbRefusal] (so no provider is reached either way). */
async function run(req: Request, rows: Record<string, Row[]>, opts: { dbRefusal?: string; failGrants?: boolean } = {}) {
  const read: string[] = [];
  const opened: { fn: string; args: Record<string, unknown> }[] = [];
  const calls: string[] = [];
  const realFetch = globalThis.fetch;
  globalThis.fetch = (input: RequestInfo | URL) => (calls.push(String(input)), Promise.resolve(Response.json({})));
  try {
    const res = await handleWith(req, admin(rows, read, opts.failGrants), () => ({
      rpc: (fn: string, args: Record<string, unknown>) => {
        opened.push({ fn, args });
        return Promise.resolve({ data: null, error: { code: opts.dbRefusal ?? "DKC07", message: "refused" } });
      },
    }));
    return { status: res.status, body: await res.json(), read, opened, calls };
  } finally {
    globalThis.fetch = realFetch;
  }
}

const refusedBeforeOpening = (r: Awaited<ReturnType<typeof run>>, why: string) => {
  assertEquals(r.status, 403, why);
  assertEquals(r.body, { error: "claim_refused", code: "DKC02" }, why);
  assertEquals(r.opened, [], `${why}: no intent is opened`);
  assertEquals(r.calls, [], `${why}: no provider is called`);
};

Deno.test("#4557 — a live access opens the customer's standalone payment, for the customer", async () => {
  const r = await run(order(SUBJECT), tables([live()]));
  assertEquals(r.opened.length, 1);
  assertEquals(r.opened[0].fn, "open_standalone_payment_intent_v1");
  assertEquals(r.opened[0].args.p_financial_subject_id, SUBJECT);
  assertEquals(r.body, { error: "claim_refused", code: "DKC07" }, "the database's answer reaches the app with its code");
  assertEquals(r.calls, []);
});

Deno.test("#4557 — an accepted access outlives its invitation code's expiry, as the database reads it", async () => {
  const r = await run(order(SUBJECT), tables([live({ expires_at: "2020-01-01T00:00:00Z" })]));
  assertEquals(r.opened.length, 1);
});

Deno.test("#4557 — without a live access of this customer here, nothing is opened", async () => {
  refusedBeforeOpening(await run(order(SUBJECT), tables([])), "no access");
  refusedBeforeOpening(await run(order(SUBJECT), tables([live({ revoked_at: "2026-11-30T10:00:00Z" })])), "a revoked access");
  refusedBeforeOpening(await run(order(SUBJECT), tables([live({ financial_subject_id: OTHER_SUBJECT })])), "another customer's access");
  refusedBeforeOpening(await run(order(SUBJECT), tables([live({ workspace_id: OTHER_WS })])), "another business's access");
  refusedBeforeOpening(await run(order(SUBJECT), tables([live({ principal_user_id: null })])), "an invitation not accepted");
  refusedBeforeOpening(await run(order(SUBJECT), tables([live({ principal_user_id: "user-2" })])), "another account's access");
  refusedBeforeOpening(await run(order(SUBJECT), tables([live({ purpose: "other" })])), "another purpose");
  refusedBeforeOpening(await run(order(SUBJECT), tables([live()]), { failGrants: true }), "an access that cannot be read");
});

Deno.test("#4557 — a customer of another business is refused, whatever access is held", async () => {
  const elsewhere = { ...customer, workspace_id: OTHER_WS };
  const r = await run(order(SUBJECT), tables([live()], [elsewhere]));
  assertEquals(r.status, 403);
  assertEquals(r.opened, []);
  assertEquals(r.calls, []);
});

Deno.test("#4557 — a monthly payment is never paid through an access: the member path answers as before", async () => {
  const r = await run(order(SUBJECT, false), tables([live()]));
  assertEquals(r.status, 403);
  assertEquals(r.body.error, "not_your_bill");
  assertEquals(r.opened, []);
  assertEquals(r.read.includes("billing_access_grants"), false, "no access is read for a monthly payment");
});

Deno.test("#4557 — an invoice of another customer named under an access is refused by the database with its code", async () => {
  const r = await run(order(SUBJECT), tables([live()]), { dbRefusal: "DKC02" });
  assertEquals(r.opened.length, 1, "the database decides which invoices are the customer's");
  assertEquals(r.body, { error: "claim_refused", code: "DKC02" });
  assertEquals(r.calls, []);
});

Deno.test("#4557 — a member paying their own invoices reads no access", async () => {
  const me = { id: SUBJECT, user_id: ME, workspace_id: WS, status: "active" };
  const r = await run(order(SUBJECT), tables([], [me]));
  assertEquals(r.opened.length, 1);
  assertEquals(r.read.includes("billing_access_grants"), false);
});
