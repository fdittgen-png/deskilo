// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4931 -- a till board selling in Germany: its sale's TSE transaction follows the same lifecycle as the app's, through
// the same function (`counter-tse-de`) and the cashier's own token.
//   * draft: the answer names the transaction its first line started (or its change updated): the TSE is synced
//     before the board gets the answer. A basket that waits for its payment's outcome (`tse_paying`) has the payment
//     cancelled at the TSE first, and the draft is sent once more.
//   * finalize: a sale the TSE has not signed yet (`tse_unsigned`) is signed once with the board's tenders, and the
//     finalize sent once more; still unsigned, the second refusal is the answer -- never a loop.
// A call to the TSE that fails is logged: the database's next answer says the rest.

import { type ExactValue, stringifyExact } from "../_shared/exact_json.ts";
import { describeError, logLine } from "../_shared/log.ts";

/** `counter-tse-de` called with [body] as the cashier ([bearer]). */
export type TseCall = (body: Record<string, unknown>, bearer: string) => Promise<void>;

type Read = { ok?: boolean; code?: string; detail?: unknown; result?: { tse?: { receipt_id?: string; action?: string } } };

async function read(res: Response): Promise<Read> {
  try {
    return JSON.parse(await res.clone().text()) as Read;
  } catch (_) { // handled: an answer that is not JSON is passed on as it is; nothing is asked of the TSE
    return {};
  }
}

/** The reason a refusal's detail names, or "". */
function reasonOf(out: Read): string {
  try {
    const detail = typeof out.detail === "string" ? JSON.parse(out.detail) : out.detail;
    return typeof detail?.reason === "string" ? detail.reason : "";
  } catch (_) { // handled: a detail that is not JSON names no reason
    return "";
  }
}

async function ask(tse: TseCall, body: Record<string, unknown>, bearer: string): Promise<void> {
  try {
    await tse(body, bearer);
  } catch (e) { // handled: the database's next answer says whether the TSE was reached
    logLine("warn", "embedded-till", "tse_unasked", { error: describeError(e) });
  }
}

/** [send] (the board's command) with the TSE around it, for a draft and a finalize; any other command as it is. */
export async function withTse(
  op: string,
  workspaceId: string,
  call: Record<string, ExactValue>,
  bearer: string,
  tse: TseCall | undefined,
  send: () => Promise<Response>,
): Promise<Response> {
  if (!tse || (op !== "draft" && op !== "finalize")) return await send();
  const first = await send();
  const out = await read(first);
  const receiptId = typeof call.p_receipt_id === "string" ? call.p_receipt_id : "";
  if (op === "draft") {
    const started = out.ok === true ? out.result?.tse : undefined;
    if (started?.action === "sync" && started.receipt_id) {
      await ask(tse, { workspace_id: workspaceId, lifecycle: { receipt_id: started.receipt_id, action: "sync" } }, bearer);
      return first;
    }
    if (out.code !== "DKL03" || reasonOf(out) !== "tse_paying" || !receiptId) return first;
    await ask(tse, { workspace_id: workspaceId, lifecycle: { receipt_id: receiptId, action: "cancel" } }, bearer);
    return await send();
  }
  if (out.code !== "DKL01" || reasonOf(out) !== "tse_unsigned" || !receiptId) return first;
  await ask(tse, {
    workspace_id: workspaceId,
    receipt_id: receiptId,
    revision: Number(stringifyExact(call.p_expected_revision ?? null)),
    tenders: JSON.parse(stringifyExact(call.p_tenders ?? [])),
  }, bearer);
  return await send();
}
