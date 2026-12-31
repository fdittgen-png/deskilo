// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The three documents that leave by e-mail (an invoice, a reminder, a purchase
// order) as the table of cases in `mail_course_test.ts` asks about them: what
// the app posts, which database functions the server calls for it, and the few
// answers that are the document's own. Everything written here is a literal,
// so the table compares with what an installed app sends and gets back, not
// with what the code under test says of itself.
//
// It holds no test itself. Its name ends as a test's does because every file of
// `_shared` that does not is part of what each function is delivered with.
import * as invoice from "../../send-invoice-email/index.ts";
import * as purchaseOrder from "../../send-purchase-order/index.ts";
import * as reminder from "../../send-reminder-email/index.ts";

/** What a database function answers, as the client hands it over. */
export type Answered = { data: unknown; error: unknown };

/** A client as the functions use one: a database function by its name. */
export type StandInDb = {
  rpc: (fn: string, args: Record<string, unknown>) => Promise<Answered>;
};

/** One of the three documents, as the table asks about it. */
export type Document = {
  /** The edge function that sends it. */
  name: string;
  /** Its handler, given the two clients; the provider is reached by `fetch`. */
  handle: (
    req: Request,
    deps: { caller: (authorization: string) => StandInDb; service: () => StandInDb },
  ) => Promise<Response>;
  /** What the app posts. */
  body: Record<string, unknown>;
  /** The database function that opens the attempt, and what it is given. */
  begin: string;
  beginArgs: Record<string, unknown>;
  /** The database function that hands out the sender and its key. */
  key: string;
  /** The database function that records the outcome. */
  finish: string;
  /** What stands before the attempt in the provider's idempotency key. */
  idempotency: string;
  /** The words for an old attempt nobody decided. */
  undecided: string;
  /** The body with one field spoiled, and the words that refuse it. */
  misread: [Record<string, unknown>, string][];
  /** The status of the call that lost when two met in the database. */
  met: number;
};

/** The attempt every case is about, and the second one where two calls meet. */
export const ATTEMPT = "00000000-0000-4000-8000-000000000003";
export const OTHER_ATTEMPT = "00000000-0000-4000-8000-000000000004";

const WORKSPACE = "00000000-0000-4000-8000-000000000001";
const RECORD = "00000000-0000-4000-8000-000000000002";

/** The letter, the same in all three: its parts are never shown in a failure. */
export const LETTER = {
  subject: "A subject of the table",
  text: "A letter of the table.",
  pdf_base64: "JVBERi0xLjQ=",
  file_name: "table-0001.pdf",
};

/** The fields all three are refused for, in the words all three use. */
const SHARED_MISREAD: [Record<string, unknown>, string][] = [
  [{ workspace_id: "1" }, "workspace_id required"],
  [{ attempt_id: "" }, "attempt_id required"],
  [{ subject: " " }, "subject required"],
  [{ subject: "a\r\nb" }, "subject required"],
  [{ pdf_base64: "" }, "pdf required"],
];

/** The three. Where they differ, the field says so with its reason. */
export const DOCUMENTS: Document[] = [
  {
    name: "send-invoice-email",
    handle: invoice.handle,
    body: {
      workspace_id: WORKSPACE,
      invoice_id: RECORD,
      kind: "first",
      language: "fr",
      attempt_id: ATTEMPT,
      ...LETTER,
    },
    begin: "begin_invoice_email_v1",
    beginArgs: {
      p_workspace_id: WORKSPACE,
      p_invoice_id: RECORD,
      p_kind: "first",
      p_language: "fr",
      p_attempt_id: ATTEMPT,
    },
    key: "business_mail_key_resolved",
    finish: "finish_invoice_email",
    idempotency: "invoice",
    undecided:
      "an earlier e-mail of this invoice has no confirmed outcome: decide it by hand",
    misread: [
      ...SHARED_MISREAD,
      [{ invoice_id: "x" }, "invoice_id required"],
      // Its own: an invoice leaves a first time, or again on purpose.
      [{ kind: "again" }, "kind required"],
      [{ language: "xx" }, "language required"],
      // Two faults at once: which one is named is part of the answer.
      [{ kind: "", language: "", subject: "" }, "kind required"],
    ],
    met: 409,
  },
  {
    name: "send-reminder-email",
    handle: reminder.handle,
    body: {
      workspace_id: WORKSPACE,
      invoice_id: RECORD,
      level: 2,
      language: "fr",
      attempt_id: ATTEMPT,
      ...LETTER,
    },
    begin: "begin_reminder_email_v1",
    beginArgs: {
      p_workspace_id: WORKSPACE,
      p_invoice_id: RECORD,
      p_level: 2,
      p_language: "fr",
      p_attempt_id: ATTEMPT,
    },
    key: "business_mail_key_resolved",
    finish: "finish_reminder_email",
    idempotency: "payment-reminder",
    undecided:
      "an earlier e-mail of this reminder has no confirmed outcome: decide it by hand",
    misread: [
      ...SHARED_MISREAD,
      [{ invoice_id: "x" }, "invoice_id required"],
      // Its own: a reminder has a level, counted from one.
      [{ level: 0 }, "level required"],
      [{ language: "xx" }, "language required"],
      [{ level: "2", language: "", subject: "" }, "level required"],
    ],
    met: 409,
  },
  {
    name: "send-purchase-order",
    handle: purchaseOrder.handle,
    // Its own: an order names its revision and no language.
    body: {
      workspace_id: WORKSPACE,
      order_id: RECORD,
      revision: 2,
      attempt_id: ATTEMPT,
      ...LETTER,
    },
    begin: "begin_purchase_order_send_v1",
    beginArgs: {
      p_workspace_id: WORKSPACE,
      p_order_id: RECORD,
      p_revision: 2,
      p_attempt_id: ATTEMPT,
    },
    // Its own: the sender of the orders has a function of its own.
    key: "purchase_order_mail_key_resolved",
    finish: "finish_purchase_order_send",
    idempotency: "purchase-order",
    // Its own words: "send of this order", not "e-mail of this ...".
    undecided:
      "an earlier send of this order has no confirmed outcome: decide it by hand",
    misread: [
      ...SHARED_MISREAD,
      [{ order_id: "x" }, "order_id required"],
      [{ revision: 0 }, "revision required"],
      [{ revision: "2", subject: "" }, "revision required"],
    ],
    // Its own: read as a wrong request, where the two others say "try again".
    met: 400,
  },
];
