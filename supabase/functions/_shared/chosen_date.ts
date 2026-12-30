// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A test business may stand on a date somebody chose. While it does, no payment provider is asked with a live key: the
// database knows the date and the stored access and refuses with DKT05; an access for tests goes on.
import { describeError, logLine } from "./log.ts";

/** The code the database refuses with, and which the app says in plain words. */
export const CHOSEN_DATE_CODE = "DKT05";

/** What an answer to the caller names it. */
export const CHOSEN_DATE = "chosen_date";

type Db = { rpc: (fn: string, args: Record<string, unknown>) => PromiseLike<{ data: unknown; error: unknown }> };

/** The answer of [ask], a connection that breaks being one that did not come. */
async function answered(ask: () => PromiseLike<{ error: unknown }>): Promise<{ error: unknown }> {
  try {
    return await ask();
  } catch (error) {
    return { error }; // handled: the caller logs it and stops
  }
}

/** Whether [provider] may be asked for [workspaceId] now: null, or why not. "unknown" is an answer that did not come; the
 * caller stops then as well, so that a lost answer never lets a live key out. A database older than the date has none. */
export async function chosenDateStop(
  fn: string,
  service: Db,
  workspaceId: string,
  provider: string,
): Promise<"refused" | "unknown" | null> {
  const { error } = await answered(() => service.rpc("refuse_payment_provider_v1", { p_workspace_id: workspaceId, p_provider: provider }));
  if (!error) return null;
  const code = (error as { code?: string }).code;
  if (code === "PGRST202") return null;
  if (code === CHOSEN_DATE_CODE) {
    logLine("info", fn, "provider_rests_on_chosen_date", { workspace_id: workspaceId, provider });
    return "refused";
  }
  logLine("error", fn, "chosen_date_unknown", { error: describeError(error) });
  return "unknown";
}
