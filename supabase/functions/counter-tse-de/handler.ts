// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 (CS7, slice 2) -- a German till sale signed by its cloud TSE before the finalize.
//
//   POST { workspace_id, receipt_id, revision, tenders }   + the cashier's bearer
//   POST { workspace_id, correction: { request_id, original_id, body } }   (#4611: a correction, signed like a sale)
//   POST { workspace_id, transfer: { request_id, call } }   (#4614: a refund, or cash paid in or out)
//
// 1. The cashier asks, with their own access token, for the sale's transaction (`counter_tse_begin_v1`, 1068): the
//    database checks their right, the draft at this revision, the business's connection, and that the tenders pay the
//    sale; it makes the transaction once and says what to sign. A transaction signed or failed already is answered as
//    it is, and nothing reaches the TSE. A correction's transaction is asked the same way
//    (`counter_tse_correction_begin_v1`, 1070): the database computes what the correction credits and signs that; and
//    a transfer's (`counter_tse_transfer_begin_v1`, #4614): the money a refund or a drawer entry moves.
// 2. The service role reads the business's secrets (`counter_tse_credentials_resolved`): they never leave this
//    function, and no log line names them.
// 3. fiskaly: the access token; the till's client registered once (admin PIN) and kept (`counter_tse_client_v1`); the
//    transaction started (revision 1) and finished with the receipt (revision 2). A transaction whose answer was lost
//    (`unknown`) is read back first and never started twice.
// 4. The outcome is recorded (`counter_tse_record_v1`): signed, with the TSE's values; or failed, with its reason, when
//    the TSE cannot be reached or refuses -- the outage procedure of AEAO zu § 146a Nr. 1.14: the sale goes on, its
//    receipt shows the failure, and the outage is recorded. An answer lost while signing is `unknown` until read back.
//
// The answer is { state, tse } -- tse being the block the frozen receipt will carry -- or a refusal of the database
// passed on with its code.

import { refuseDelegated } from "../_shared/delegated.ts";
import { describeError, logLine } from "../_shared/log.ts";
import { ok } from "../_shared/respond.ts";
import { type Credentials, Fiskaly, type FiskalyTx, isSigned, signedAnswer } from "./fiskaly.ts";

export type Rpc = (
  fn: string,
  args: Record<string, unknown>,
  // deno-lint-ignore no-explicit-any
) => PromiseLike<{ data: any; error: { message: string; code?: string; details?: string } | null }>;

/** A call made as the cashier: their bearer and the installation's public key; the database's answer as it came. */
export type AsCashier = (fn: string, args: Record<string, unknown>, bearer: string) => Promise<{ status: number; body: unknown }>;

export type Deps = {
  /** The service role's calls. */
  rpc: Rpc;
  asCashier: AsCashier;
  /** How this function reaches fiskaly (a fake in the tests). */
  fetchImpl: typeof fetch;
  /** A new client id for a till that has none. */
  newId: () => string;
};

const FN = "counter-tse-de";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

type Begun = {
  tx_id: string;
  state: "requested" | "unknown" | "signed" | "failed";
  till_id: string;
  tss_id: string;
  client_id: string | null;
  schema: Record<string, unknown>;
  signed: Record<string, unknown> | null;
};

function refusal(code: string, status: number, detail?: unknown): Response {
  return ok({ error: code, ...(detail === undefined ? {} : { detail }) }, status);
}

/** What the cashier asks to begin: a sale's transaction, a correction's (#4611) or a transfer's (#4614); null else. */
function beginCall(
  ws: string,
  body: { receipt_id?: unknown; revision?: unknown; tenders?: unknown; correction?: unknown; transfer?: unknown },
): { fn: string; args: Record<string, unknown> } | null {
  const t = body.transfer;
  if (t !== undefined) {
    if (typeof t !== "object" || t === null) return null;
    const { request_id, call } = t as Record<string, unknown>;
    if (typeof request_id !== "string" || !UUID.test(request_id) || typeof call !== "object" || call === null ||
        Array.isArray(call) || !["refund", "paid_in", "paid_out"].includes((call as Record<string, unknown>).kind as string)) {
      return null;
    }
    return { fn: "counter_tse_transfer_begin_v1", args: { p_workspace_id: ws, p_request_id: request_id, p_call: call } };
  }
  const c = body.correction;
  if (c !== undefined) {
    if (typeof c !== "object" || c === null) return null;
    const { request_id, original_id, body: lines } = c as Record<string, unknown>;
    if (typeof request_id !== "string" || !UUID.test(request_id) || typeof original_id !== "string" ||
        !UUID.test(original_id) || typeof lines !== "object" || lines === null || Array.isArray(lines)) {
      return null;
    }
    return {
      fn: "counter_tse_correction_begin_v1",
      args: { p_workspace_id: ws, p_request_id: request_id, p_original_id: original_id, p_body: lines },
    };
  }
  const receipt = body.receipt_id, revision = body.revision;
  if (typeof receipt !== "string" || !UUID.test(receipt) || typeof revision !== "number" ||
      !Number.isInteger(revision) || revision < 1 || !Array.isArray(body.tenders)) {
    return null;
  }
  return {
    fn: "counter_tse_begin_v1",
    args: { p_workspace_id: ws, p_receipt_id: receipt, p_expected_revision: revision, p_tenders: body.tenders },
  };
}

export async function handle(req: Request, deps: Deps, requestId = ""): Promise<Response> {
  if (req.method === "OPTIONS") return ok({});
  if (req.method !== "POST") return refusal("method", 405);
  const delegated = refuseDelegated(req);
  if (delegated) return delegated;
  const bearer = (req.headers.get("authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!bearer) return refusal("unauthenticated", 401);
  let body: { workspace_id?: unknown; receipt_id?: unknown; revision?: unknown; tenders?: unknown; correction?: unknown; transfer?: unknown };
  try {
    body = await req.json();
  } catch (_) { // handled: a body that is not JSON is refused as malformed
    return refusal("malformed", 400);
  }
  const ws = body.workspace_id;
  if (typeof ws !== "string" || !UUID.test(ws)) return refusal("malformed", 400);
  const asked = beginCall(ws, body);
  if (!asked) return refusal("malformed", 400);

  // 1. the sale's or the correction's transaction, asked by the cashier
  const begun = await deps.asCashier(asked.fn, asked.args, bearer);
  if (begun.status !== 200) return ok(begun.body, begun.status);
  const tx = begun.body as Begun;
  if (tx.state === "signed" || tx.state === "failed") {
    return ok({ state: tx.state, tse: tx.signed ?? { state: tx.state, tx_id: tx.tx_id } });
  }

  // 2. the business's secrets, read by the service role
  const creds = await deps.rpc("counter_tse_credentials_resolved", { p_workspace_id: ws });
  if (creds.error || !creds.data) {
    logLine("error", FN, "credentials_unread", { workspace_id: ws }, requestId);
    return record(deps, ws, tx.tx_id, "failed", { reason: "not_connected" }, requestId);
  }
  const fiskaly = new Fiskaly(deps.fetchImpl, creds.data as Credentials);

  // 3. fiskaly
  const auth = await fiskaly.auth();
  if (auth.kind !== "ok") return record(deps, ws, tx.tx_id, "failed", { reason: reasonOf(auth, "auth") }, requestId);

  let clientId = tx.client_id;
  if (!clientId) {
    clientId = deps.newId();
    const client = await fiskaly.registerClient(clientId, `deskilo-till-${tx.till_id}`);
    if (client.kind !== "ok") return record(deps, ws, tx.tx_id, "failed", { reason: reasonOf(client, "client") }, requestId);
    const kept = await deps.rpc("counter_tse_client_v1", {
      p_workspace_id: ws,
      p_till_id: tx.till_id,
      p_client_id: clientId,
      p_serial: client.body.serial_number ?? "",
    });
    if (kept.error) throw new Error(`counter_tse_client_v1: ${kept.error.message}`);
  }

  // a transaction whose answer was lost is read back, never started twice
  if (tx.state === "unknown") {
    const held = await fiskaly.getTx(tx.tx_id);
    if (held.kind === "ok" && isSigned(held.body)) return record(deps, ws, tx.tx_id, "signed", signedAnswer(held.body), requestId);
    if (held.kind === "unreachable") return record(deps, ws, tx.tx_id, "failed", { reason: "unreachable" }, requestId);
    if (held.kind === "ok" && held.body.state === "ACTIVE") {
      return finish(deps, fiskaly, ws, tx, clientId, (held.body.latest_revision ?? 1) + 1, requestId);
    }
    // not known to the TSE: it never started; start it now
  }

  const started = await fiskaly.putTx(tx.tx_id, 1, { state: "ACTIVE", client_id: clientId });
  if (started.kind === "unreachable") return lost(deps, fiskaly, ws, tx, requestId);
  if (started.kind === "refused") return record(deps, ws, tx.tx_id, "failed", { reason: reasonOf(started, "start") }, requestId);
  return finish(deps, fiskaly, ws, tx, clientId, 2, requestId);
}

/** The transaction finished with the receipt at [revision]: signed, or what became of it. */
async function finish(
  deps: Deps,
  fiskaly: Fiskaly,
  ws: string,
  tx: Begun,
  clientId: string,
  revision: number,
  requestId: string,
): Promise<Response> {
  const done = await fiskaly.putTx(tx.tx_id, revision, { state: "FINISHED", client_id: clientId, schema: tx.schema });
  if (done.kind === "ok" && isSigned(done.body)) return record(deps, ws, tx.tx_id, "signed", signedAnswer(done.body), requestId);
  if (done.kind === "unreachable") return lost(deps, fiskaly, ws, tx, requestId);
  return record(deps, ws, tx.tx_id, "failed", { reason: done.kind === "refused" ? reasonOf(done, "finish") : "unsigned" }, requestId);
}

/** No answer while signing: the transaction is unknown, read back once; still no answer, the TSE is out of reach. */
async function lost(deps: Deps, fiskaly: Fiskaly, ws: string, tx: Begun, requestId: string): Promise<Response> {
  await record(deps, ws, tx.tx_id, "unknown", {}, requestId);
  const held = await fiskaly.getTx(tx.tx_id);
  if (held.kind === "ok" && isSigned(held.body)) return record(deps, ws, tx.tx_id, "signed", signedAnswer(held.body), requestId);
  return record(deps, ws, tx.tx_id, "failed", { reason: "unreachable" }, requestId);
}

function reasonOf(a: { kind: string; code?: string }, step: string): string {
  return a.kind === "refused" ? `${step}_refused:${a.code}` : "unreachable";
}

async function record(
  deps: Deps,
  ws: string,
  txId: string,
  state: "signed" | "failed" | "unknown",
  answer: Record<string, unknown> | FiskalyTx,
  requestId: string,
): Promise<Response> {
  const r = await deps.rpc("counter_tse_record_v1", { p_workspace_id: ws, p_tx_id: txId, p_state: state, p_answer: answer });
  if (r.error) {
    logLine("error", FN, "record_failed", { tx_id: txId, state, error: describeError(r.error) }, requestId);
    throw new Error(`counter_tse_record_v1: ${r.error.message}`);
  }
  if (state === "failed") logLine("warn", FN, "tse_failed", { tx_id: txId, reason: (answer as { reason?: string }).reason }, requestId);
  return ok({ state, tse: r.data });
}
