// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a received original is, read from its bytes alone: neither the name nor
// a header of the platform is asked. The data inside a PDF is found in
// embedded.ts. Read by receive-e-invoice for what a platform hands over and by
// send-e-invoice for what a person uploads: one reading for both ways in.

/** The longest original taken: an invoice with its attachments stays well below, and the function's memory holds it twice
 * (as bytes and as base64). The table's check holds the same number. */
export const ORIGINAL_BYTES = 10 * 1024 * 1024;
/** The longest file name kept, by the platforms' published description; the table's check holds the same number. */
const FILE_NAME_CHARS = 255;

/** [value] as a file name: its last path part, without control, invisible or direction characters, cut to length. */
export function fileNameOf(value: unknown): string {
  if (typeof value !== "string") return "";
  const last = value.split(/[\\/]/).at(-1)!.replace(/\p{C}/gu, "").trim();
  return last === "." || last === ".." ? "" : [...last].slice(0, FILE_NAME_CHARS).join("");
}

/** How a document stands in the table: its type and its bytes, the invoice's data
 * where it does not stand in the bytes themselves (a PDF's), and the reason when
 * nobody can read it. Without a reason it waits. */
export type Received = {
  type: "xml" | "pdf" | null;
  bytes: Uint8Array<ArrayBuffer> | null;
  xml: string | null;
  reason: "too_large" | "empty" | "not_available" | "not_delivered" | "unknown_type" | "no_data" | "not_processed" | null;
};

/** A document of which nothing usable came, for [reason]. */
export const unreadable = (reason: NonNullable<Received["reason"]>): Received => ({ type: null, bytes: null, xml: null, reason });

/** The first bytes that say what a file is; a byte order mark and blank lines before them are passed over. */
const HEAD_BYTES = 1024;

/** The start of [bytes] as text, in the encoding its byte order mark names, else UTF-8. */
function head(bytes: Uint8Array): string {
  const encoding = bytes[0] === 0xff && bytes[1] === 0xfe ? "utf-16le" : bytes[0] === 0xfe && bytes[1] === 0xff ? "utf-16be" : "utf-8";
  return new TextDecoder(encoding).decode(bytes.subarray(0, HEAD_BYTES)).trimStart();
}

/** An original as it is stored: an XML waits as it is, whatever its root (the app's reader decides), a PDF waits for the
 * data inside it, anything else is unreadable and keeps its bytes. */
export function receivedDocument(bytes: Uint8Array<ArrayBuffer>): Received {
  if (bytes.byteLength === 0) return unreadable("empty");
  const start = head(bytes);
  if (start.startsWith("%PDF-")) return { type: "pdf", bytes, xml: null, reason: null };
  // A web page begins like an XML document and is none: a platform's error page is no invoice.
  const xml = /^<(\?xml\s|!--|[A-Za-z_])/.test(start) && !/<(!doctype\s+html|html)[\s>]/i.test(start);
  return { type: xml ? "xml" : null, bytes, xml: null, reason: xml ? null : "unknown_type" };
}
