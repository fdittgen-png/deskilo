// SPDX-License-Identifier: AGPL-3.0-or-later
//
// federation-inbox — verify_jwt OFF; authenticity from the backchannel
// envelope: HMAC-SHA256 with the key of one relationship and direction,
// over the method, the path, the source and target installation, the
// event id, the request time, the SHA-256 of the raw body and the key id.
//
// This function only carries the request into the database: the raw body
// bytes (base64, never re-serialised) and the `x-deskilo-*` headers go to
// `federation_inbox_accept`, which holds the key (Vault), verifies the
// signature and the digest, remembers the event id and applies the status.
// No key, no decision and no secret lives here. The answer's HTTP status
// tells the sender what to do: 2xx done (applied, a retry, or superseded),
// 401 retry later (a key not configured or rotated here yet), any other 4xx
// refused for good, 5xx retry. A `duplicate` (the same event again) also
// carries `first_outcome`, what the first delivery decided: the sender books
// a retry of a refused event as refused, never as delivered (#2563).

import { env as readEnv, KEYS } from "../_shared/config.ts";
import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2.121.0";
import { describeError, logLine } from "../_shared/log.ts";
import { base64, envelopeOf, signedPath } from "../_shared/envelope.ts";
import { ok } from "../_shared/respond.ts";
import { guard } from "../_shared/serve.ts";

const FN = "federation-inbox";

/// A status assertion is a few hundred bytes; the database refuses more
/// than this too, so an oversized body is never read into it.
export const MAX_BODY_BYTES = 16384; // not-mirrored: the request size of the function

const STATUS: Record<string, number> = {
  applied: 200,
  renewed: 200,
  staged: 200,
  reconciled: 200,
  duplicate: 200,
  superseded: 200,
  held: 200,
  malformed: 400,
  bad_digest: 400,
  unauthorized: 401,
  event_conflict: 409,
  revision_conflict: 409,
  snapshot_conflict: 409,
  future_request: 422,
  stale_request: 422,
  future_assertion: 422,
  expired_assertion: 422,
  wrong_issuer: 422,
  unlinked_subject: 422,
  foreign_workspace: 422,
  unenrolled_source: 422,
  unverified: 422,
  expired_snapshot: 422,
};

export interface Deps {
  admin: () => SupabaseClient;
}

const defaultDeps: Deps = {
  admin: () =>
    createClient(
      readEnv(KEYS.supabaseUrl)!,
      readEnv(KEYS.supabaseServiceRoleKey)!,
    ),
};

function answer(status: number, outcome: string, firstOutcome?: string): Response {
  const body = firstOutcome === undefined ? { outcome } : { outcome, first_outcome: firstOutcome };
  return ok(body, status);
}

export async function handle(req: Request, deps: Deps = defaultDeps): Promise<Response> {
  if (req.method !== "POST") return answer(405, "method_not_allowed");
  const declared = Number(req.headers.get("content-length") ?? "0");
  if (declared > MAX_BODY_BYTES) return answer(413, "too_large");
  const raw = new Uint8Array(await req.arrayBuffer());
  if (raw.byteLength === 0 || raw.byteLength > MAX_BODY_BYTES) {
    return answer(raw.byteLength === 0 ? 400 : 413, raw.byteLength === 0 ? "malformed" : "too_large");
  }
  const { data, error } = await deps.admin().rpc("federation_inbox_accept", {
    p_method: req.method,
    p_path: signedPath(req),
    p_headers: envelopeOf(req),
    p_body_b64: base64(raw),
  });
  if (error) {
    logLine("error", FN, "unavailable", { error: describeError(error) });
    return answer(500, "unavailable");
  }
  const result = data as { outcome?: unknown; first_outcome?: unknown } | null;
  const outcome = String(result?.outcome ?? "");
  const status = STATUS[outcome];
  if (status === undefined) {
    logLine("error", FN, "unknown_outcome", { outcome });
    return answer(500, "unavailable");
  }
  const first = result?.first_outcome;
  if (outcome === "duplicate" && typeof first === "string" && first !== "") {
    return answer(status, outcome, first);
  }
  return answer(status, outcome);
}

/** The function as it is served: whatever [handle] throws is the envelope (#4412). */
export const serve = (deps: Deps = defaultDeps) => guard(FN, (req) => handle(req, deps));

if (import.meta.main) Deno.serve(serve());
