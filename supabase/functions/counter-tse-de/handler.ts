// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 (CS7, slice 2) -- a German till sale signed by its cloud TSE before the finalize.
//
//   POST { workspace_id, receipt_id, revision, tenders }   + the cashier's bearer
//   POST { workspace_id, correction: { request_id, original_id, body } }   (#4611: a correction, signed like a sale)
//   POST { workspace_id, transfer: { request_id, call } }   (#4614: a refund, or cash paid in or out; #5016: a till
//                                                          payment of an invoice)
//   POST { workspace_id, lifecycle: { receipt_id, action } }   (#4931: sync, cancel or emptied -- lifecycle.ts)
//   POST { workspace_id, sweep: {} }   (#4931: the transactions marked for their cancellation, closed at the TSE)
//
// #4931 -- a sale's transaction starts with the first line of its basket: the database keeps its id and the time of
// its start from that draft on, and the till's client starts it at the TSE (`lifecycle`, `sync`). The payment then
// finishes the same transaction after the revision the TSE holds; a sale whose start never reached the TSE is
// started and finished here, as before.
//
// 1. The cashier asks, with their own access token, for the sale's transaction (`counter_tse_begin_v1`): the
//    database checks their right, the draft at this revision, the business's connection, and that the tenders pay the
//    sale; it says what to sign. A transaction signed or failed already is answered as it is, and nothing reaches the
//    TSE. A correction's transaction is asked the same way (`counter_tse_correction_begin_v1`, 1070): the database
//    computes what the correction credits and signs that; and a transfer's (`counter_tse_transfer_begin_v1`, #4614):
//    the money a refund or a drawer entry moves.
// 2. The service role reads the business's secrets (`counter_tse_credentials_resolved`): they never leave this
//    function, and no log line names them.
// 3. fiskaly: the access token; the till's client registered once (admin PIN) and kept (`counter_tse_client_v1`); the
//    transaction started (revision 1, unless the TSE holds it already) and finished with the receipt at the next
//    revision. A transaction whose answer was lost (`unknown`) is read back first and never started twice; a finish
//    refused because a revision was written meanwhile is read back and sent once more after it.
// 4. The outcome is recorded (`counter_tse_record_v1`): signed, with the TSE's values; or failed, with its reason, when
//    the TSE cannot be reached or refuses -- the outage procedure of AEAO zu § 146a Nr. 1.14: the sale goes on, its
//    receipt shows the failure, and the outage is recorded. An answer lost while signing is `unknown` until read back.
//
// The answer is { state, tse } -- tse being the block the frozen receipt will carry -- or a refusal of the database
// passed on with its code.

import { refuseDelegated } from "../_shared/delegated.ts";
import { ok } from "../_shared/respond.ts";
import { type Fiskaly, isSigned, signedAnswer } from "./fiskaly.ts";
import { cancel, sweep, sync } from "./lifecycle.ts";
import { type Begun, clientFor, type Deps, openFiskaly, reasonOf, record } from "./steps.ts";

export type { AsCashier, Deps, Rpc } from "./steps.ts";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const LIFECYCLE_ACTIONS = ["sync", "cancel", "emptied"];
/** #4614 a refund, cash paid in or out; #5016 a till payment of an invoice (a receivable settled, no VAT split), and its reversal. */
const TRANSFER_KINDS = ["refund", "paid_in", "paid_out", "invoice_payment", "invoice_payment_reversal"];

type Body = {
  workspace_id?: unknown;
  receipt_id?: unknown;
  revision?: unknown;
  tenders?: unknown;
  correction?: unknown;
  transfer?: unknown;
  lifecycle?: unknown;
  sweep?: unknown;
};

function refusal(code: string, status: number, detail?: unknown): Response {
  return ok({ error: code, ...(detail === undefined ? {} : { detail }) }, status);
}

/** A transfer's begin (#4614), or null when malformed. */
function transferCall(ws: string, t: unknown): { fn: string; args: Record<string, unknown> } | null {
  if (typeof t !== "object" || t === null) return null;
  const { request_id, call } = t as Record<string, unknown>;
  if (typeof request_id !== "string" || !UUID.test(request_id) || typeof call !== "object" || call === null ||
      Array.isArray(call) || !TRANSFER_KINDS.includes((call as Record<string, unknown>).kind as string)) {
    return null;
  }
  return { fn: "counter_tse_transfer_begin_v1", args: { p_workspace_id: ws, p_request_id: request_id, p_call: call } };
}

/** A correction's begin (#4611), or null when malformed. */
function correctionCall(ws: string, c: unknown): { fn: string; args: Record<string, unknown> } | null {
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

/** A sale's lifecycle call (#4931), or null when malformed. */
function lifecycleCall(ws: string, l: unknown): { fn: string; args: Record<string, unknown> } | null {
  if (typeof l !== "object" || l === null) return null;
  const { receipt_id, action } = l as Record<string, unknown>;
  if (typeof receipt_id !== "string" || !UUID.test(receipt_id) || !LIFECYCLE_ACTIONS.includes(action as string)) return null;
  return { fn: "counter_tse_lifecycle_v1", args: { p_workspace_id: ws, p_receipt_id: receipt_id, p_action: action } };
}

/** What the cashier asks: a sale's transaction, a correction's, a transfer's or a sale's lifecycle; null else. */
function beginCall(ws: string, body: Body): { fn: string; args: Record<string, unknown> } | null {
  if (body.lifecycle !== undefined) return lifecycleCall(ws, body.lifecycle);
  if (body.transfer !== undefined) return transferCall(ws, body.transfer);
  if (body.correction !== undefined) return correctionCall(ws, body.correction);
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
  let body: Body;
  try {
    body = await req.json();
  } catch (_) { // handled: a body that is not JSON is refused as malformed
    return refusal("malformed", 400);
  }
  const ws = body.workspace_id;
  if (typeof ws !== "string" || !UUID.test(ws)) return refusal("malformed", 400);
  if (body.sweep !== undefined) return sweep(deps, ws, bearer, requestId);
  const asked = beginCall(ws, body);
  if (!asked) return refusal("malformed", 400);

  // 1. the transaction, asked by the cashier
  const begun = await deps.asCashier(asked.fn, asked.args, bearer);
  if (begun.status !== 200) return ok(begun.body, begun.status);
  if ((begun.body as { state?: string }).state === "none") return ok({ state: "none" });
  const tx = begun.body as Begun;
  if (body.lifecycle !== undefined) {
    return asked.args.p_action === "sync" ? sync(deps, ws, tx, requestId) : cancel(deps, ws, tx, requestId);
  }
  if (tx.state === "signed" || tx.state === "failed" || tx.state === "cancelled") {
    return ok({ state: tx.state, tse: tx.signed ?? { state: tx.state, tx_id: tx.tx_id } });
  }

  // 2. and 3. the business's session at fiskaly and the till's client
  const fiskaly = await openFiskaly(deps, ws, requestId);
  if (typeof fiskaly === "string") return record(deps, ws, tx.tx_id, "failed", { reason: fiskaly }, requestId);
  const client = await clientFor(deps, fiskaly, ws, tx);
  if (typeof client === "string") return record(deps, ws, tx.tx_id, "failed", { reason: client }, requestId);
  const clientId = client.id;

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

  // #4931 -- started at the first line already: the finish continues it after the revision the TSE holds
  const heldAt = tx.state === "requested" ? tx.provider_revision ?? 0 : 0;
  if (heldAt > 0) return finish(deps, fiskaly, ws, tx, clientId, heldAt + 1, requestId);
  const started = await fiskaly.putTx(tx.tx_id, 1, { state: "ACTIVE", client_id: clientId });
  if (started.kind === "unreachable") return lost(deps, fiskaly, ws, tx, requestId);
  if (started.kind === "refused") return record(deps, ws, tx.tx_id, "failed", { reason: reasonOf(started, "start") }, requestId);
  return finish(deps, fiskaly, ws, tx, clientId, 2, requestId);
}

/** The transaction finished with the receipt at [revision]: signed, or what became of it. A refusal because another
 * revision was written meanwhile (an update of the basket that crossed the payment) is read back, and the finish sent
 * once more after the revision the TSE holds. */
async function finish(
  deps: Deps,
  fiskaly: Fiskaly,
  ws: string,
  tx: Begun,
  clientId: string,
  revision: number,
  requestId: string,
  again = true,
): Promise<Response> {
  const done = await fiskaly.putTx(tx.tx_id, revision, { state: "FINISHED", client_id: clientId, schema: tx.schema });
  if (done.kind === "ok" && isSigned(done.body)) return record(deps, ws, tx.tx_id, "signed", { ...signedAnswer(done.body), revision }, requestId);
  if (done.kind === "unreachable") return lost(deps, fiskaly, ws, tx, requestId);
  if (done.kind === "refused" && again) {
    const held = await fiskaly.getTx(tx.tx_id);
    if (held.kind === "ok" && isSigned(held.body)) return record(deps, ws, tx.tx_id, "signed", signedAnswer(held.body), requestId);
    const at = held.kind === "ok" && held.body.state === "ACTIVE" ? held.body.latest_revision ?? 0 : 0;
    if (at >= revision) return finish(deps, fiskaly, ws, tx, clientId, at + 1, requestId, false);
  }
  return record(deps, ws, tx.tx_id, "failed", { reason: done.kind === "refused" ? reasonOf(done, "finish") : "unsigned" }, requestId);
}

/** No answer while signing: the transaction is unknown, read back once; still no answer, the TSE is out of reach. */
async function lost(deps: Deps, fiskaly: Fiskaly, ws: string, tx: Begun, requestId: string): Promise<Response> {
  await record(deps, ws, tx.tx_id, "unknown", {}, requestId);
  const held = await fiskaly.getTx(tx.tx_id);
  if (held.kind === "ok" && isSigned(held.body)) return record(deps, ws, tx.tx_id, "signed", signedAnswer(held.body), requestId);
  return record(deps, ws, tx.tx_id, "failed", { reason: "unreachable" }, requestId);
}
