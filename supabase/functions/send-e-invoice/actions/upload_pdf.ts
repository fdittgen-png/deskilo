// SPDX-License-Identifier: AGPL-3.0-or-later
//
// send-e-invoice -- the `upload_pdf` action. A person uploads a supplier's invoice as a PDF. It is read by the code that
// reads the delivered ones and stands beside them (einvoice_deliveries), so it is filed, set aside or unreadable as they
// are, and its original stays. No setting of a platform is needed. The database judges the person's rights and the feature.

import type { Action } from "../common.ts";
import { json } from "../common.ts";
import { fromBase64 } from "../connectors/common.ts";
import { embeddedInvoice } from "../../_shared/embedded.ts";
import { logLine } from "../../_shared/log.ts";
import { fileNameOf, ORIGINAL_BYTES, receivedDocument } from "../../_shared/received_document.ts";

/** The longest one file is read: as long as a whole run of receive-e-invoice. */
const READING_MS = 60_000;
/** The characters of the longest original in base64: a longer text is refused before it is unpacked. */
const CONTENT_CHARS = 4 * Math.ceil(ORIGINAL_BYTES / 3);

/** What the database refuses, by its code: the status and the key of the answer. */
const REFUSALS: Record<string, [number, string]> = {
  DKN01: [403, "not_allowed"],
  DKI14: [409, "feature_off"],
};

/** The bytes [content] holds in base64, or null when it is no base64. */
function bytesOf(content: string): Uint8Array<ArrayBuffer> | null {
  try {
    return fromBase64(content);
  } catch {
    // handled: the caller refuses the file; the error's words could quote it
    return null;
  }
}

/** Answers {delivery_id, state, reason} of the document, also when it was there already. A refusal is a fixed key in
 * `error`, and nothing is stored: not_a_pdf, too_large, not_processed (the time was over: it can be sent again),
 * not_allowed, feature_off or upload_failed. */
export const upload_pdf: Action = async ({ store, payload, workspaceId, userId }) => {
  const content: unknown = payload.content_base64;
  if (typeof content !== "string") return json({ error: "not_a_pdf" }, 400);
  if (content.length > CONTENT_CHARS) return json({ error: "too_large" }, 413);
  const bytes = bytesOf(content);
  if (bytes === null || receivedDocument(bytes).type !== "pdf") return json({ error: "not_a_pdf" }, 400);
  // the last group of the base64 can hold a byte or two more than the bound
  if (bytes.byteLength > ORIGINAL_BYTES) return json({ error: "too_large" }, 413);
  const until = Date.now() + READING_MS;
  const xml = await embeddedInvoice(bytes, () => Date.now() > until);
  if (xml === undefined) return json({ error: "not_processed" }, 503);
  try {
    return json(await store.storeUpload({ workspaceId, userId, fileName: fileNameOf(payload.file_name), bytes, xml }));
  } catch (error) {
    const code = String((error as { code?: unknown }).code ?? "");
    if (Object.hasOwn(REFUSALS, code)) {
      const [status, key] = REFUSALS[code];
      return json({ error: key }, status);
    }
    // the code alone: the error's own words can quote the document
    logLine("error", "send-e-invoice", "upload_failed", { kind: /^[A-Z0-9]{5,8}$/.test(code) ? code : "unknown" });
    return json({ error: "upload_failed" }, 500);
  }
};
