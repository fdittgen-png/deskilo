// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one course the three mail senders take (send-invoice-email,
// send-reminder-email, send-purchase-order), in this order:
//   1. The request is opened: no delegated token, a session, a body within
//      its limit that the document can read.
//   2. The document's `begin_*`, with the CALLER's token, decides who may send
//      and opens the attempt. The same attempt id replays it, and the answer
//      says whether it may still leave: by the call that opened it, or by a
//      young replay. An older pending attempt is never sent again (the
//      provider's idempotency window is not relied on): a person decides it.
//   3. The provider is called with the attempt id as its idempotency key.
//   4. The document's `finish_*` (service role) records what came back:
//      accepted, refused (its reason) or unconfirmed: a timeout, a 5xx, an
//      unreadable receipt. Unconfirmed is never retried here.
//
// An attempt opened here is always finished, whatever comes of the call; a
// failure to record it leaves it pending, which blocks a second send just the
// same. What is the document's own (its body, its rights, its database
// functions, its words) stands in the code of its function and is handed in
// as a [MailDocument]; nothing of it comes from the request.

import { createClient } from "npm:@supabase/supabase-js@2.121.0";
import { readBoundedText } from "./body.ts";
import { env as readEnv, KEYS } from "./config.ts";
import { CORS, preflight } from "./cors.ts";
import { refuseDelegated } from "./delegated.ts";
import { MAIL_BODY_MAX_BYTES } from "./limits.ts";
import { logLine } from "./log.ts";
import {
  type OrderMailResult,
  type SendOrder,
  sendOrderViaResend,
} from "./resend.ts";
import { ok, refuse, refuseDb } from "./respond.ts";

/** The database functions a document is sent with: to open its attempt, to
 * read the sender and its key, to record the outcome. A fixed set: a name can
 * be none but these, and no part of one document goes with another's. */
export type MailFunctions =
  | {
    begin: "begin_invoice_email_v1";
    key: "business_mail_key_resolved";
    finish: "finish_invoice_email";
  }
  | {
    begin: "begin_reminder_email_v1";
    key: "business_mail_key_resolved";
    finish: "finish_reminder_email";
  }
  | {
    begin: "begin_purchase_order_send_v1";
    key: "purchase_order_mail_key_resolved";
    finish: "finish_purchase_order_send";
  };

/** What every document's body has once it is read. */
export type MailLetter = {
  workspace_id: string;
  attempt_id: string;
  subject: string;
  text: string;
  pdf_base64: string;
  file_name: string;
};

/** What a document has of its own on the shared course. */
export type MailDocument<T extends MailLetter> = {
  /** The edge function, as its log lines name it. */
  fn: "send-invoice-email" | "send-reminder-email" | "send-purchase-order";
  /** Reads and checks a body; the words of a refusal otherwise. */
  parse: (body: unknown) => T | { error: string };
  functions: MailFunctions;
  /** What the function that opens the attempt is given. */
  beginArgs: (parsed: T) => Record<string, unknown>;
  /** What is sent, in the provider's idempotency key. */
  kind: NonNullable<SendOrder["kind"]>;
  /** The words for an earlier attempt that a person decides. */
  undecided: string;
};

/** A database client, as far as the course uses one. */
export type Db = {
  rpc: (
    fn: MailFunctions[keyof MailFunctions],
    args: Record<string, unknown>,
  ) => PromiseLike<{ data: unknown; error: unknown }>;
};

/** What the course reaches the outside with. */
export type MailDeps = {
  /** A client bound to the caller's own token. */
  caller: (authorization: string) => Db;
  /** The service role, for the key and the outcome only. */
  service: () => Db;
  /** Sends one mail; the Resend transport in production. */
  send?: typeof sendOrderViaResend;
};

/** The clients of the running server, from its environment. */
export function mailDeps(): MailDeps {
  const url = readEnv(KEYS.supabaseUrl)!;
  return {
    caller: (authorization) =>
      createClient(url, readEnv(KEYS.supabaseAnonKey)!, {
        global: { headers: { Authorization: authorization } },
      }),
    service: () => createClient(url, readEnv(KEYS.supabaseServiceRoleKey)!),
  };
}

/** The attempt the database opened or found again. */
type Attempt = { state: string; recipient: string; sendable: boolean };

/** The attempt in the answer of a `begin_*`, or null when it names none. */
function attemptOf(data: unknown): Attempt | null {
  if (typeof data !== "object" || data === null) return null;
  const d = data as Record<string, unknown>;
  return typeof d.id === "string" && typeof d.state === "string" &&
      typeof d.recipient === "string"
    ? {
      state: d.state,
      recipient: d.recipient,
      sendable: d.sendable === true,
    }
    : null;
}

/** The database's codes that mean "not now": an earlier attempt still open,
 * and another call that got there first. The request is not wrong. */
const NOT_NOW = ["55000", "40001"];

/** The answer to a `begin_*` that refused: no right, not now, or a request
 * that is wrong as it stands. */
function notBegun(error: unknown): Response {
  const e = error as { code?: string; message?: string };
  const status = e.code === "42501" ? 403 : NOT_NOW.includes(e.code ?? "") ? 409 : 400;
  return refuseDb(e, status);
}

/** Sends one document by e-mail: the whole course described above, the same
 * for the three, with what is [document]'s own handed in. */
export async function sendDocument<T extends MailLetter>(
  req: Request,
  deps: MailDeps,
  document: MailDocument<T>,
): Promise<Response> {
  const opened = await openMailRequest(req, document.parse);
  if (opened instanceof Response) return opened;
  const { authorization, parsed } = opened;
  const { begin, key, finish } = document.functions;

  const begun = await deps.caller(authorization).rpc(begin, document.beginArgs(parsed));
  if (begun.error) return notBegun(begun.error);
  const attempt = attemptOf(begun.data);
  if (!attempt) return refuse("no attempt", 500);
  // An attempt that already has its outcome is answered as it is.
  if (attempt.state !== "pending") return ok(begun.data);
  // An older pending attempt may have left: a person decides it.
  if (!attempt.sendable) {
    return ok({ error: document.undecided, code: "55000" }, 409);
  }

  const service = deps.service();
  const config = await service.rpc(key, { p_workspace_id: parsed.workspace_id });
  const c = (config.data ?? {}) as Record<string, unknown>;
  let result: OrderMailResult;
  if (
    config.error || typeof c.api_key !== "string" ||
    typeof c.sender_email !== "string"
  ) {
    result = { kind: "refused", reason: "mail_not_configured" };
  } else {
    result = await (deps.send ?? sendOrderViaResend)({
      apiKey: c.api_key,
      sender: c.sender_email,
      senderName: typeof c.sender_name === "string" ? c.sender_name.trim() : "",
      recipient: attempt.recipient,
      subject: subjectOf(begun.data, parsed.subject),
      text: parsed.text,
      pdfBase64: parsed.pdf_base64,
      fileName: parsed.file_name,
      attemptId: parsed.attempt_id.replace(/-/g, ""),
      kind: document.kind,
    });
  }

  const finished = await service.rpc(finish, {
    p_attempt_id: parsed.attempt_id,
    ...outcomeOf(result),
  });
  if (finished.error) {
    logLine("error", document.fn, "outcome_not_recorded");
    return ok({
      error: "the outcome could not be recorded",
      state: "pending",
    }, 502);
  }
  return ok(finished.data);
}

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
