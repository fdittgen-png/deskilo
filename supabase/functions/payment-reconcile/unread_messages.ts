// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The businesses whose messages of a payment provider nobody could read, because the access was missing. Once the access is
// whole again the provider's next message is read, and the operator has nothing left to do: the mark goes.
import { withEnvironment, lacksAccess } from "../_shared/paypal_access.ts";
import { accessOf } from "../_shared/stripe_access.ts";
import { markMessages, unreadMessages } from "../_shared/unread_messages.ts";
import type { Db } from "./index.ts";

type Row = Record<string, unknown>;
type Env = (name: string) => string | undefined;

/** Whether a business that stored [stored] can read the messages of [provider], as the provider's webhook judges it. */
export function readsMessages(provider: string, stored: Row, env: Env): boolean {
  if (provider === "stripe") {
    const { secret, key } = accessOf(stored, env);
    return !!secret && !!key;
  }
  if (provider === "paypal") return !lacksAccess(withEnvironment(stored as Record<string, string>, env));
  return !!(stored.api_key ?? env("MOLLIE_API_KEY"));
}

/** Takes away the marks of the businesses that can read their messages again; [credentials] answers null when the store
 * could not be read, and the mark stays. */
export async function clearReadableAgain(
  fn: string,
  service: Db,
  env: Env,
  credentials: (service: Db, workspaceId: string, provider: string) => Promise<Row | null>,
): Promise<void> {
  for (const { workspace_id, provider } of await unreadMessages(fn, service)) {
    const stored = await credentials(service, workspace_id, provider);
    if (stored && readsMessages(provider, stored, env)) await markMessages(fn, service, workspace_id, provider, false);
  }
}
