// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5160 — what the three mail senders (send-invoice-email,
// send-reminder-email, send-purchase-order) share: the opening of a request
// and the outcome as their `finish_*` records it. What is the document's own
// (its body, its rights, its RPCs) stays in each function.

import { readBoundedText } from "./body.ts";
import { CORS, preflight } from "./cors.ts";
import { refuseDelegated } from "./delegated.ts";
import { MAIL_BODY_MAX_BYTES } from "./limits.ts";
import type { OrderMailResult } from "./resend.ts";
import { ok, refuse } from "./respond.ts";

/** A request that may go on: the caller's token and its checked body. */
export type MailRequest<T> = { authorization: string; parsed: T };

/** Opens a mail request: the preflight answered, a delegated token and a
 * caller without a session refused, the body read no further than
 * [maxBytes] (UTF-8 bytes) and checked by [parse]. Every refusal comes
 * before any database call. */
export async function openMailRequest<T>(
  req: Request,
  parse: (body: unknown) => T | { error: string },
  maxBytes: number = MAIL_BODY_MAX_BYTES,
): Promise<Response | MailRequest<T>> {
  if (req.method === "OPTIONS") return preflight();
  // #1614 — an assistant's delegated token never reaches a mail sender.
  const delegated = refuseDelegated(req, CORS);
  if (delegated) return delegated;
  const authorization = req.headers.get("Authorization") ?? "";
  if (!authorization) return refuse("not signed in", 401);
  const text = await readBoundedText(req, maxBytes);
  if (text === null) return refuse("body too large", 400);
  let payload: unknown;
  try {
    payload = JSON.parse(text);
  } catch {
    // handled: a body that is not JSON is a refusal, answered here
    return refuse("invalid body", 400);
  }
  const parsed = parse(payload);
  if (typeof parsed === "object" && parsed !== null && "error" in parsed) {
    return ok({ error: parsed.error }, 400);
  }
  return { authorization, parsed: parsed as T };
}

/** The subject a mail leaves with. The database says whether the address of
 * the customer or the supplier was replaced by the sender's own, because the
 * business is a test side; the word before the subject is put here, so it
 * stands there whichever version of the app wrote the subject. */
export function subjectOf(attempt: unknown, subject: string): string {
  const replaced = typeof attempt === "object" && attempt !== null &&
    (attempt as Record<string, unknown>).recipient_replaced === true;
  return replaced ? `[Test] ${subject}` : subject;
}

/** The outcome of one send as a sender's `finish_*` records it. */
export function outcomeOf(result: OrderMailResult) {
  switch (result.kind) {
    case "accepted":
      return {
        p_outcome: "accepted",
        p_provider_id: result.providerId,
        p_reason: "",
      };
    case "refused":
      return {
        p_outcome: "refused",
        p_provider_id: "",
        p_reason: result.reason,
      };
    default:
      return {
        p_outcome: "unconfirmed",
        p_provider_id: "",
        p_reason: "no confirmed answer",
      };
  }
}
