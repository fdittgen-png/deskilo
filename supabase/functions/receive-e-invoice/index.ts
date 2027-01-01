// SPDX-License-Identifier: AGPL-3.0-or-later
//
// receive-e-invoice -- the invoices of a business's suppliers, fetched from its
// French platform and stored as they came. The database's hourly job
// (einvoice_receive_tick) calls it; nobody else does.
//
// Who may call it: that job, with the shared secret from Vault in
// `x-deskilo-receive-secret` (EINVOICE_RECEIVE_SECRET here), or the exact
// service credential (an operator's run by hand). A delegated token is refused
// first.
//
// One run claims the businesses one at a time, each under a lease, until none is
// due or the run's time is spent; the rest wait for the next run. What a
// business's round does is in round.ts, what the platform is asked in
// platform.ts, what a file is in _shared/received_document.ts, the data inside
// a PDF in _shared/embedded.ts. A failing business ends its own
// round only. The answer and the log hold counts, fixed kinds and ids of
// businesses: nothing of the platform and nothing of a document.

import { createClient } from "npm:@supabase/supabase-js@2.121.0";
import { env as readEnv, KEYS } from "../_shared/config.ts";
import { refuseDelegated } from "../_shared/delegated.ts";
import { logLine } from "../_shared/log.ts";
import { ok, refuse } from "../_shared/respond.ts";
import { type Resolver, resolveHost, safeFetch } from "../_shared/safe_fetch.ts";
import { sameSecret } from "../_shared/same_secret.ts";
import { type Began, guardJob, notScheduled } from "../_shared/serve.ts";
import { CALL_TIMEOUT_MS } from "./platform.ts";
import { type Claim, type Db, errorKind, FN, Round, RUN_BUDGET_MS } from "./round.ts";

export const RECEIVE_SECRET_HEADER = "x-deskilo-receive-secret";
/** The time is looked at before every page and every document, so a round ends within one call of the run's budget; the
 * lease leaves room for that call, the token's and the database's answers. A run that died gives its business back
 * after it. */
export const LEASE_SECONDS = (RUN_BUDGET_MS + 4 * CALL_TIMEOUT_MS) / 1000;

export type Deps = {
  /** The service role: the claim, the documents and the result. */
  service: () => Db;
  env: (name: string) => string | undefined;
  fetch: typeof fetch;
  resolve: Resolver;
  now: () => number;
};

const defaultDeps: Deps = {
  service: () =>
    createClient(readEnv(KEYS.supabaseUrl)!, readEnv(KEYS.supabaseServiceRoleKey)!) as unknown as Db,
  env: readEnv,
  fetch: (input, init) => fetch(input, init),
  resolve: resolveHost,
  now: () => Date.now(),
};

/** The database job's secret, or the exact service credential. */
function mayReceive(req: Request, secret: string | undefined, serviceKey: string | undefined): boolean {
  const sent = req.headers.get(RECEIVE_SECRET_HEADER);
  if (secret && sent && sameSecret(sent, secret)) return true;
  const bearer = (req.headers.get("authorization") ?? "").match(/^Bearer\s+(.+)$/i)?.[1];
  return !!(serviceKey && bearer && sameSecret(bearer, serviceKey));
}

/** One run over the businesses that are due. */
export async function handle(req: Request, deps: Deps = defaultDeps, began: Began = notScheduled): Promise<Response> {
  if (req.method !== "POST") return refuse("method_not_allowed", 405);
  const delegated = refuseDelegated(req);
  if (delegated) return delegated;
  if (!mayReceive(req, deps.env("EINVOICE_RECEIVE_SECRET"), deps.env("SUPABASE_SERVICE_ROLE_KEY"))) {
    return refuse("not allowed", 401);
  }
  const requestId = began("deskilo-einvoice-receive");
  const db = deps.service();
  const platformFetch = safeFetch(deps.fetch, deps.resolve);
  const started = deps.now();
  const spent = () => deps.now() - started >= RUN_BUDGET_MS;
  const run = crypto.randomUUID();
  const read: Array<Record<string, unknown>> = [];
  while (!spent()) {
    const claimed = await db.rpc("einvoice_receive_claim_v1", { p_run: run, p_lease_seconds: LEASE_SECONDS });
    if (claimed.error) {
      logLine("error", FN, "claim_failed", { kind: errorKind(claimed.error) }, requestId);
      return refuse("claim_failed", 500, undefined, { read });
    }
    const claim = ((claimed.data ?? []) as Claim[])[0];
    if (!claim) break;
    const result = await new Round(db, claim, platformFetch, spent).read();
    if (result.failure) logLine("warn", FN, "round_ended", { workspace: claim.workspace_id, ...result.failure });
    const finished = await db.rpc("einvoice_receive_finish_v1", {
      p_workspace_id: claim.workspace_id,
      p_lease_token: claim.lease_token,
      p_result: result,
    });
    const kept = !finished.error && finished.data === true;
    if (!kept) {
      logLine("error", FN, "result_not_kept", {
        workspace: claim.workspace_id,
        kind: finished.error ? errorKind(finished.error) : "lease_lost",
      });
    }
    // the flow ids stay out of the answer: they are the platform's
    const { undelivered: _, ...counts } = result;
    read.push({ workspace: claim.workspace_id, ...counts, kept });
  }
  return ok({ read });
}

/** The function as it is served: whatever [handle] throws is the envelope. */
export const serve = (deps: Deps = defaultDeps) => guardJob(FN, deps.service, (req, began) => handle(req, deps, began));

if (import.meta.main) Deno.serve(serve());
