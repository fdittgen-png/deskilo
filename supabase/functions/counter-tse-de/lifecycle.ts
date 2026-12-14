// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4931 -- a German sale's transaction between its first line and its payment, at the TSE.
//
//   * sync: the transaction the first line of the basket started (in the database) is started ACTIVE at the TSE
//     (revision 1); each later change of the basket is an update of the same transaction at the next revision, with the
//     basket as it stands. Out of reach, nothing is recorded: the transaction stays open with its identity, and the
//     payment starts or continues it (an outage is recorded when the finish fails).
//   * cancel: a sale cancelled before its tender, a basket emptied, a sale left in a closed session, or a transaction an
//     earlier revision left behind. The TSE is asked what it holds first: signed already, it is recorded signed (the
//     sale is then finalized as signed); unknown to the TSE, it never started there and is recorded cancelled; ACTIVE,
//     it is cancelled at the next revision and the TSE's answer is kept. Out of reach, it stays marked for its
//     cancellation, and the next sweep tries again.
//   * sweep: the business's transactions marked for their cancellation, closed one after the other.
// The provider's semantics of an update and a cancellation are as read from fiskaly SIGN DE v2's reference; they are to
// be validated with the provider's sandbox (NOT RUN: waits on the owner's commercial terms) and the fiscal adviser.

import { logLine } from "../_shared/log.ts";
import { ok } from "../_shared/respond.ts";
import { Fiskaly, type FiskalyTx, isSigned, signedAnswer } from "./fiskaly.ts";
import { type Begun, clientFor, type Deps, FN, isFinal, openFiskaly, record, recordOnly } from "./steps.ts";

/** The most transactions one sweep closes; the rest wait for the next one. */
export const SWEEP_LIMIT = 20; // not-mirrored: the batch one sweep closes; the database clamps what it lists (1 to 100)

/** The TSE's answer of a closed transaction, kept with its revision. */
function closedAnswer(tx: FiskalyTx): Record<string, unknown> {
  return { ...signedAnswer(tx), revision: tx.latest_revision ?? 0 };
}

/** Starts or updates [tx] at the TSE; answers what the TSE now holds. */
export async function sync(deps: Deps, ws: string, tx: Begun, requestId: string): Promise<Response> {
  if (isFinal(tx.state)) return ok({ state: tx.state, tse: tx.signed ?? { state: tx.state, tx_id: tx.tx_id } });
  if (tx.closing) return cancel(deps, ws, tx, requestId);
  // the payment finishes it: nothing more is sent while it is under way, or while its answer is read back
  if (tx.tendered || tx.state === "unknown") return ok({ state: tx.state, provider_revision: tx.provider_revision ?? 0 });
  const fiskaly = await openFiskaly(deps, ws, requestId);
  if (typeof fiskaly === "string") return ok({ state: tx.state, provider: fiskaly });
  const client = await clientFor(deps, fiskaly, ws, tx);
  if (typeof client === "string") return ok({ state: tx.state, provider: client });
  const revision = (tx.provider_revision ?? 0) + 1;
  const body = revision === 1
    ? { state: "ACTIVE", client_id: client.id }
    : { state: "ACTIVE", client_id: client.id, schema: tx.schema };
  const put = await fiskaly.putTx(tx.tx_id, revision, body);
  let held = put.kind === "ok" ? revision : 0;
  if (put.kind !== "ok") {
    // a revision written meanwhile (or an answer lost): the TSE says how far it holds the transaction
    const read = await fiskaly.getTx(tx.tx_id);
    if (read.kind === "ok" && read.body.state === "ACTIVE") held = read.body.latest_revision ?? 0;
    logLine("warn", FN, "tse_sync_unanswered", { tx_id: tx.tx_id, revision, kind: put.kind }, requestId);
  }
  if (held === 0) return ok({ state: tx.state, provider: "unreachable" });
  const tse = await recordOnly(deps, ws, tx.tx_id, "active", { revision: held }, requestId);
  return ok({ state: tx.state, provider_revision: tse.provider_revision ?? held });
}

/** Closes [tx] at the TSE as the TSE holds it: signed, cancelled, never started, or still marked when out of reach. */
export async function cancel(deps: Deps, ws: string, tx: Begun, requestId: string, open?: Fiskaly | string): Promise<Response> {
  if (isFinal(tx.state)) return ok({ state: tx.state, tse: tx.signed ?? { state: tx.state, tx_id: tx.tx_id } });
  // no client registered for the till: the start never reached the TSE
  if (!tx.client_id) return record(deps, ws, tx.tx_id, "cancelled", { never_started: true }, requestId);
  const fiskaly = open ?? await openFiskaly(deps, ws, requestId);
  if (typeof fiskaly === "string") return ok({ state: tx.state, closing: true, provider: fiskaly });
  const held = await fiskaly.getTx(tx.tx_id);
  if (held.kind === "refused" && held.status === 404) {
    return record(deps, ws, tx.tx_id, "cancelled", { never_started: true }, requestId);
  }
  if (held.kind !== "ok") return ok({ state: tx.state, closing: true, provider: "unreachable" });
  if (isSigned(held.body)) return record(deps, ws, tx.tx_id, "signed", signedAnswer(held.body), requestId);
  if (held.body.state === "CANCELLED") return record(deps, ws, tx.tx_id, "cancelled", closedAnswer(held.body), requestId);
  const revision = (held.body.latest_revision ?? tx.provider_revision ?? 0) + 1;
  const done = await fiskaly.putTx(tx.tx_id, revision, { state: "CANCELLED", client_id: tx.client_id });
  if (done.kind !== "ok") {
    logLine("warn", FN, "tse_cancel_unanswered", { tx_id: tx.tx_id, revision, kind: done.kind }, requestId);
    return ok({ state: tx.state, closing: true, provider: done.kind === "refused" ? `cancel_refused:${done.code}` : "unreachable" });
  }
  return record(deps, ws, tx.tx_id, "cancelled", closedAnswer({ ...done.body, latest_revision: done.body.latest_revision ?? revision }), requestId);
}

/** Closes the business's transactions marked for their cancellation, [SWEEP_LIMIT] at most: how many closed, how many wait. */
export async function sweep(deps: Deps, ws: string, bearer: string, requestId: string): Promise<Response> {
  const listed = await deps.asCashier("counter_tse_sweep_v1", { p_workspace_id: ws, p_limit: SWEEP_LIMIT }, bearer);
  if (listed.status !== 200) return ok(listed.body, listed.status);
  const { pending = [], remaining = 0 } = listed.body as { pending?: Begun[]; remaining?: number };
  let closed = 0;
  let open: Fiskaly | string | undefined;
  for (const tx of pending) {
    if (tx.client_id && open === undefined) open = await openFiskaly(deps, ws, requestId);
    const out = await (await cancel(deps, ws, tx, requestId, open)).json() as { state?: string; closing?: boolean };
    if (!out.closing) closed++;
  }
  return ok({ closed, waiting: pending.length - closed + remaining });
}
