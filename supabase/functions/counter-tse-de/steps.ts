// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369, #4931 -- what every path of the German TSE endpoint shares: the database it calls (the service role, and the
// cashier with their own token), the transaction as the database describes it, the session at fiskaly with the
// business's secrets and the till's client, and the outcome recorded with `counter_tse_record_v1`.

import { describeError, logLine } from "../_shared/log.ts";
import { ok } from "../_shared/respond.ts";
import { type Credentials, Fiskaly, type FiskalyTx } from "./fiskaly.ts";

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

export const FN = "counter-tse-de";

/** A transaction as the database describes it (`counter_tse_tx_brief`, migration of #4931). */
export type Begun = {
  tx_id: string;
  state: "requested" | "unknown" | "signed" | "failed" | "cancelled";
  till_id: string;
  tss_id: string;
  client_id: string | null;
  schema: Record<string, unknown>;
  signed: Record<string, unknown> | null;
  /** The revision the TSE holds it at: 0 before its start reached the TSE. */
  provider_revision?: number;
  /** The payment was asked: the finish is under way. */
  tendered?: boolean;
  /** Marked for its cancellation at the TSE. */
  closing?: boolean;
};

export type Recorded = "active" | "signed" | "failed" | "unknown" | "cancelled";

/** Whether [state] is an outcome: nothing more is sent to the TSE for it. */
export function isFinal(state: string): boolean {
  return state === "signed" || state === "failed" || state === "cancelled";
}

export function reasonOf(a: { kind: string; code?: string }, step: string): string {
  return a.kind === "refused" ? `${step}_refused:${a.code}` : "unreachable";
}

/** The business's session at fiskaly (its secrets read by the service role, its access token), or why there is none. */
export async function openFiskaly(deps: Deps, ws: string, requestId: string): Promise<Fiskaly | string> {
  const creds = await deps.rpc("counter_tse_credentials_resolved", { p_workspace_id: ws });
  if (creds.error || !creds.data) {
    logLine("error", FN, "credentials_unread", { workspace_id: ws }, requestId);
    return "not_connected";
  }
  const fiskaly = new Fiskaly(deps.fetchImpl, creds.data as Credentials);
  const auth = await fiskaly.auth();
  return auth.kind === "ok" ? fiskaly : reasonOf(auth, "auth");
}

/** The till's client: the one kept, or one registered now with the admin PIN and kept; or why there is none. */
export async function clientFor(deps: Deps, fiskaly: Fiskaly, ws: string, tx: Begun): Promise<{ id: string } | string> {
  if (tx.client_id) return { id: tx.client_id };
  const clientId = deps.newId();
  const client = await fiskaly.registerClient(clientId, `deskilo-till-${tx.till_id}`);
  if (client.kind !== "ok") return reasonOf(client, "client");
  const kept = await deps.rpc("counter_tse_client_v1", {
    p_workspace_id: ws,
    p_till_id: tx.till_id,
    p_client_id: clientId,
    p_serial: client.body.serial_number ?? "",
  });
  if (kept.error) throw new Error(`counter_tse_client_v1: ${kept.error.message}`);
  return { id: clientId };
}

/** What the TSE answered, recorded; the database's block of the transaction. */
export async function recordOnly(
  deps: Deps,
  ws: string,
  txId: string,
  state: Recorded,
  answer: Record<string, unknown> | FiskalyTx,
  requestId: string,
): Promise<Record<string, unknown>> {
  const r = await deps.rpc("counter_tse_record_v1", { p_workspace_id: ws, p_tx_id: txId, p_state: state, p_answer: answer });
  if (r.error) {
    logLine("error", FN, "record_failed", { tx_id: txId, state, error: describeError(r.error) }, requestId);
    throw new Error(`counter_tse_record_v1: ${r.error.message}`);
  }
  if (state === "failed") logLine("warn", FN, "tse_failed", { tx_id: txId, reason: (answer as { reason?: string }).reason }, requestId);
  return r.data as Record<string, unknown>;
}

/** [recordOnly], answered as `{ state, tse }`. */
export async function record(
  deps: Deps,
  ws: string,
  txId: string,
  state: Recorded,
  answer: Record<string, unknown> | FiskalyTx,
  requestId: string,
): Promise<Response> {
  return ok({ state, tse: await recordOnly(deps, ws, txId, state, answer, requestId) });
}
