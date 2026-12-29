// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A notice of a payment provider for a business that has left this server. Its
// books are closed here and stand on another server, which asks the provider
// for each open payment itself. The notice is kept once, for the owner to read,
// and accepted, so the provider stops asking. Before the business has left, and
// while it only rests, nothing is accepted: the write that follows is refused
// and the provider delivers again.
import { describeError, logLine } from "./log.ts";

/** What a notice says: `none` is a payment that ended or has not been paid. */
export type LateKind = "payment" | "refund" | "chargeback" | "payout" | "none";

/** The one call this needs of the service role. */
type Db = {
  rpc: (fn: string, args: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }>;
};

/** What the notice names: the payment by its number, or by the intent that does
 * not know its number yet; a payout by the business it is for. */
export type LateNotice = {
  provider: string;
  number: string;
  kind: LateKind;
  intent?: string | null;
  workspace?: string;
};

/** Whether the business of [notice] has left this server and the notice was
 * kept. False when the database cannot say (it may not know the question yet):
 * then the function [fn] goes on as it always did. Asked only once the notice is
 * proven genuine. */
export async function tookLate(db: Db, fn: string, notice: LateNotice): Promise<boolean> {
  try {
    const { data, error } = await db.rpc("payment_late_note_v1", {
      p_provider: notice.provider,
      p_number: notice.number,
      p_kind: notice.kind,
      p_intent: notice.intent ?? null,
      p_workspace: notice.workspace ?? null,
    });
    if (error) logLine("warn", fn, "late_notice_not_asked", { error: describeError(error) });
    if (data !== true) return false;
  } catch (e) {
    logLine("warn", fn, "late_notice_not_asked", { error: describeError(e) });
    return false;
  }
  logLine("info", fn, "late_notice_kept", { number: notice.number, kind: notice.kind });
  return true;
}
