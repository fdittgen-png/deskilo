// SPDX-License-Identifier: AGPL-3.0-or-later
//
// business-inbox -- a message of a business on another server. verify_jwt is off: its authority is the envelope, signed with
// the key of one link (or, before there is a link, with the ticket of an invitation), and only the database holds those keys.
//
// This function carries the raw bytes and the envelope into `business_inbox_accept` and its answer back. It reads no more than
// 256 KB, counted while they arrive, and decides nothing. The body says what became of the message; the status tells a sender
// that knows no body whether to come again: 2xx done, 401, 423 and 5xx later, any other 4xx never.

import { env as readEnv, KEYS } from "../_shared/config.ts";
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2.121.0";
import { readBoundedBytes } from "../_shared/body.ts";
import { base64, envelopeOf, signedPath } from "../_shared/envelope.ts";
import { describeError, logLine } from "../_shared/log.ts";
import { ok } from "../_shared/respond.ts";
import { guard } from "../_shared/serve.ts";

const FN = "business-inbox";

/** The most one message may weigh; the database refuses more than this too. */
export const MAX_BODY_BYTES = 262144; // not-mirrored: the request size of the function

/** What the database may answer, and its status. */
export const STATUS: Record<string, number> = {
  applied: 200,
  duplicate: 200,
  superseded: 200,
  // what the business decided about an order, with what the other side needs to know of it
  confirmed_already: 200,
  declined_already: 200,
  currency_differs: 200,
  malformed: 400,
  bad_digest: 400,
  unauthorized: 401,
  event_conflict: 409,
  terms_differ: 409,
  order_differs: 409,
  link_ended: 410,
  link_paused: 423,
  clock_differs: 422,
  server_not_allowed: 422,
  environment_differs: 422,
  same_business: 422,
  other_business: 422,
  wrong_side: 422,
  party_linked: 422,
  not_available: 422,
  invitation_used: 422,
  invitation_expired: 422,
  unknown_kind: 422,
  unknown_method: 422,
  unknown_order: 422,
  too_many_lines: 422,
  order_refused: 422,
  // nothing was taken and nothing is refused: a sender that hears 5xx brings the same message again
  at_rest: 503,
  // the same for a business that is on another server now; its address goes along for a sender that knows the word
  moved: 503,
};

/** Why an order was not taken, as far as the business that sent it can act on it. */
const ORDER_REASONS = new Set(["too_many_open"]);

export interface Deps {
  /** The service role: only it may hand a message to the database. */
  admin: () => Pick<SupabaseClient, "rpc">;
}

const defaultDeps: Deps = {
  admin: () => createClient(readEnv(KEYS.supabaseUrl)!, readEnv(KEYS.supabaseServiceRoleKey)!),
};

/** One message: bounded, carried into the database, its answer carried back. */
export async function handle(req: Request, deps: Deps = defaultDeps): Promise<Response> {
  if (req.method !== "POST") return ok({ outcome: "method_not_allowed" }, 405);
  const raw = await readBoundedBytes(req, MAX_BODY_BYTES);
  if (raw === null) return ok({ outcome: "too_large" }, 413);
  if (raw.byteLength === 0) return ok({ outcome: "malformed" }, 400);
  const { data, error } = await deps.admin().rpc("business_inbox_accept", {
    p_method: req.method,
    p_path: signedPath(req),
    p_headers: envelopeOf(req),
    p_body_b64: base64(raw),
  });
  if (error) {
    logLine("error", FN, "unavailable", { error: describeError(error) });
    return ok({ outcome: "unavailable" }, 500);
  }
  const result = data as { outcome?: unknown; answer?: unknown } | null;
  const outcome = String(result?.outcome ?? "");
  const status = STATUS[outcome];
  if (status === undefined) {
    logLine("error", FN, "unknown_outcome", { outcome });
    return ok({ outcome: "unavailable" }, 500);
  }
  if ((status === 200 || outcome === "moved") && result?.answer) return ok({ outcome, answer: result.answer }, status);
  // only what was taken has an answer, and a business that moved its address: a refusal says its word, an order that was not
  // taken a reason beside it when the sender can act on it, and nothing else
  const reason = (result?.answer as { reason?: unknown } | undefined)?.reason;
  const said = outcome === "order_refused" && ORDER_REASONS.has(String(reason));
  return ok(said ? { outcome, answer: { reason } } : { outcome }, status);
}

/** The function as it is served: whatever [handle] throws is the envelope of an error. */
export const serve = (deps: Deps = defaultDeps) => guard(FN, (req) => handle(req, deps));

if (import.meta.main) Deno.serve(serve());
