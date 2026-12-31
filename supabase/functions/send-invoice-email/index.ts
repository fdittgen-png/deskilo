// SPDX-License-Identifier: AGPL-3.0-or-later
//
// send-invoice-email — e-mails an issued invoice to its customer through the
// business's own Resend sender.
//
// The CLIENT builds the invoice with the same builder share and download
// use, in the customer's document language, and posts the bytes, the
// subject and the text here with that language. The function writes no words
// of its own but "[Test]" before the subject of a mail from the test side of
// a business, which the database addressed to its sender. The key never
// reaches a phone: it lives in Vault and only the service role reads it.
//
// The course (opening the attempt, sending, recording) is the one of
// `_shared/mail_send.ts`. The invoice's own:
//   - `begin_invoice_email_v1` decides who may send: a native session that
//     issues invoices, the invoiceEmail feature, an invoice of the space that
//     is not voided, the sender configured, the customer's address on file.
//     The first e-mail of an invoice leaves once; "send again" is its own
//     deliberate attempt.
//   - `finish_invoice_email` records the outcome and nothing else: no event
//     and no push (the customer was told of the invoice when it was issued).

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
  kind: "first" | "resend";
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
  const kind = str("kind");
  if (kind !== "first" && kind !== "resend") return { error: "kind required" };
  // No language, no letter: the server never chooses one for the customer.
  if (!LANGUAGES.has(str("language"))) return { error: "language required" };
  if (!str("subject").trim() || /[\r\n]/.test(str("subject"))) {
    return { error: "subject required" };
  }
  if (!str("pdf_base64")) return { error: "pdf required" };
  return {
    workspace_id: str("workspace_id"),
    invoice_id: str("invoice_id"),
    kind,
    language: str("language"),
    attempt_id: str("attempt_id"),
    subject: str("subject").trim(),
    text: str("text"),
    pdf_base64: str("pdf_base64"),
    file_name: str("file_name"),
  };
}

/** An invoice on the shared course. */
const INVOICE: MailDocument<SendRequest> = {
  fn: "send-invoice-email",
  parse: parseSendRequest,
  functions: {
    begin: "begin_invoice_email_v1",
    key: "business_mail_key_resolved",
    finish: "finish_invoice_email",
  },
  beginArgs: (parsed) => ({
    p_workspace_id: parsed.workspace_id,
    p_invoice_id: parsed.invoice_id,
    p_kind: parsed.kind,
    p_language: parsed.language,
    p_attempt_id: parsed.attempt_id,
  }),
  kind: "invoice",
  undecided:
    "an earlier e-mail of this invoice has no confirmed outcome: decide it by hand",
  notNow: ["55000", "40001"],
};

/** Answers one request to send. */
export function handle(req: Request, deps: MailDeps): Promise<Response> {
  return sendDocument(req, deps, INVOICE);
}

if (import.meta.main) {
  const deps = mailDeps();
  Deno.serve(guard(INVOICE.fn, (req) => handle(req, deps)));
}
