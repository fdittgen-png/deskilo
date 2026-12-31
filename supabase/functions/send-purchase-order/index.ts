// SPDX-License-Identifier: AGPL-3.0-or-later
//
// send-purchase-order — e-mails a purchase order to its supplier through the
// space's own Resend sender.
//
// The CLIENT builds the PDF with the same report system that prints it and
// posts the bytes here. The key never reaches a phone: it lives in Vault and
// only the service role reads it.
//
// The course (opening the attempt, sending, recording) is the one of
// `_shared/mail_send.ts`. The order's own:
//   - `begin_purchase_order_send_v1` decides who may send: managePurchases,
//     the flags, a draft that names its recipient, the mail configured.
//   - `finish_purchase_order_send` marks the order as sent, by e-mail, when
//     it was accepted.

import {
  type MailDeps,
  mailDeps,
  type MailDocument,
  sendDocument,
} from "../_shared/mail_send.ts";
import { guard } from "../_shared/serve.ts";

export type { Db } from "../_shared/mail_send.ts";
/** The most a request body may weigh. */
export { MAIL_BODY_MAX_BYTES as MAX_BODY_BYTES } from "../_shared/limits.ts";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** The body of a request, once it is read. */
export type SendRequest = {
  workspace_id: string;
  order_id: string;
  revision: number;
  attempt_id: string;
  subject: string;
  text: string;
  pdf_base64: string;
  file_name: string;
};

/** Reads and checks a body; the words of a refusal otherwise. */
export function parseSendRequest(
  body: unknown,
): SendRequest | { error: string } {
  if (typeof body !== "object" || body === null) {
    return { error: "invalid body" };
  }
  const b = body as Record<string, unknown>;
  const str = (k: string) => (typeof b[k] === "string" ? (b[k] as string) : "");
  for (const k of ["workspace_id", "order_id", "attempt_id"]) {
    if (!UUID.test(str(k))) return { error: `${k} required` };
  }
  const revision = typeof b.revision === "number" ? b.revision : NaN;
  if (!Number.isInteger(revision) || revision < 1) {
    return { error: "revision required" };
  }
  if (!str("subject").trim() || /[\r\n]/.test(str("subject"))) {
    return { error: "subject required" };
  }
  if (!str("pdf_base64")) return { error: "pdf required" };
  return {
    workspace_id: str("workspace_id"),
    order_id: str("order_id"),
    revision,
    attempt_id: str("attempt_id"),
    subject: str("subject").trim(),
    text: str("text"),
    pdf_base64: str("pdf_base64"),
    file_name: str("file_name"),
  };
}

/** A purchase order on the shared course. */
const PURCHASE_ORDER: MailDocument<SendRequest> = {
  fn: "send-purchase-order",
  parse: parseSendRequest,
  functions: {
    begin: "begin_purchase_order_send_v1",
    key: "purchase_order_mail_key_resolved",
    finish: "finish_purchase_order_send",
  },
  beginArgs: (parsed) => ({
    p_workspace_id: parsed.workspace_id,
    p_order_id: parsed.order_id,
    p_revision: parsed.revision,
    p_attempt_id: parsed.attempt_id,
  }),
  kind: "purchase-order",
  undecided:
    "an earlier send of this order has no confirmed outcome: decide it by hand",
  notNow: ["55000"],
};

/** Answers one request to send. */
export function handle(req: Request, deps: MailDeps): Promise<Response> {
  return sendDocument(req, deps, PURCHASE_ORDER);
}

if (import.meta.main) {
  const deps = mailDeps();
  Deno.serve(guard(PURCHASE_ORDER.fn, (req) => handle(req, deps)));
}
