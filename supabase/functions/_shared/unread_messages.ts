// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A message about a payment that arrives while the access of its business is missing is answered so that the provider sends
// it again. The operator reads in the list of the jobs that such messages arrive: once for each business and provider,
// until payment-reconcile finds the access again. It is a mark and never the reason for an answer: one that cannot be kept
// is logged, and the next message tries again.
import { describeError, logLine } from "./log.ts";

type Answer = { data: unknown; error: unknown };
type Db = { rpc: (fn: string, args: Record<string, unknown>) => PromiseLike<Answer> };

/** The answer of [ask], a connection that breaks being an error like any other. */
async function answered(ask: () => PromiseLike<Answer>): Promise<Answer> {
  try {
    return await ask();
  } catch (error) {
    return { data: null, error }; // handled: the caller logs it
  }
}

/** Whether the server is older than these marks. */
const unknownToServer = (error: unknown) => (error as { code?: string }).code === "PGRST202";

/** Keeps whether messages of [provider] for [workspaceId] are [unread]: nobody can read them, or they can be read again. */
export async function markMessages(fn: string, service: Db, workspaceId: string, provider: string, unread: boolean): Promise<void> {
  const { error } = await answered(() =>
    service.rpc("payment_messages_unread_v1", { p_workspace_id: workspaceId, p_provider: provider, p_unread: unread })
  );
  if (error && !unknownToServer(error)) logLine("error", fn, "unread_messages_not_marked", { error: describeError(error) });
}

/** The businesses and providers whose messages could not be read; none when the server does not say. */
export async function unreadMessages(fn: string, service: Db): Promise<Array<{ workspace_id: string; provider: string }>> {
  const { data, error } = await answered(() => service.rpc("payment_messages_unread_list_v1", {}));
  if (error && !unknownToServer(error)) logLine("error", fn, "unread_messages_not_listed", { error: describeError(error) });
  return error ? [] : (data ?? []) as Array<{ workspace_id: string; provider: string }>;
}
