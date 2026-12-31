// SPDX-License-Identifier: AGPL-3.0-or-later
//
// send-reminder-email — e-mails a payment reminder letter to the customer
// through the business's own Resend sender.
//
// The CLIENT builds the letter with the same report system that prints it,
// in the customer's document language, and posts the bytes, the subject and
// the text here with that language. The key never reaches a phone: it lives
// in Vault and only the service role reads it.
//
// The course (opening the attempt, sending, recording) is the one of
// `_shared/mail_send.ts`. The reminder's own:
//   - `begin_reminder_email_v1` decides who may send: a native session that
//     issues invoices, the reminderEmail feature, an invoice that owes and is
//     not on hold, the level the rules give now, the sender configured, the
//     customer's address on file. One e-mail per invoice and level may leave.
//   - `finish_reminder_email` counts the reminder when it was accepted, with
//     its e-mail evidence; refused or unconfirmed, nothing is counted.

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
const LANGUAGES = new Set(["en", "fr", "de", "es", "it"]);

/** The body of a request, once it is read. */
export type SendRequest = {
  workspace_id: string;
  invoice_id: string;
  level: number;
  language: string;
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
  for (const k of ["workspace_id", "invoice_id", "attempt_id"]) {
    if (!UUID.test(str(k))) return { error: `${k} required` };
  }
  const level = typeof b.level === "number" ? b.level : NaN;
  if (!Number.isInteger(level) || level < 1) {
    return { error: "level required" };
  }
  // No language, no letter: the server never chooses one for the customer.
  if (!LANGUAGES.has(str("language"))) return { error: "language required" };
  if (!str("subject").trim() || /[\r\n]/.test(str("subject"))) {
    return { error: "subject required" };
  }
  if (!str("pdf_base64")) return { error: "pdf required" };
  return {
    workspace_id: str("workspace_id"),
    invoice_id: str("invoice_id"),
    level,
    language: str("language"),
    attempt_id: str("attempt_id"),
    subject: str("subject").trim(),
    text: str("text"),
    pdf_base64: str("pdf_base64"),
    file_name: str("file_name"),
  };
}

/** A payment reminder on the shared course. */
const REMINDER: MailDocument<SendRequest> = {
  fn: "send-reminder-email",
  parse: parseSendRequest,
  functions: {
    begin: "begin_reminder_email_v1",
    key: "business_mail_key_resolved",
    finish: "finish_reminder_email",
  },
  beginArgs: (parsed) => ({
    p_workspace_id: parsed.workspace_id,
    p_invoice_id: parsed.invoice_id,
    p_level: parsed.level,
    p_language: parsed.language,
    p_attempt_id: parsed.attempt_id,
  }),
  kind: "payment-reminder",
  undecided:
    "an earlier e-mail of this reminder has no confirmed outcome: decide it by hand",
  notNow: ["55000", "40001"],
};

/** Answers one request to send. */
export function handle(req: Request, deps: MailDeps): Promise<Response> {
  return sendDocument(req, deps, REMINDER);
}

if (import.meta.main) {
  const deps = mailDeps();
  Deno.serve(guard(REMINDER.fn, (req) => handle(req, deps)));
}
