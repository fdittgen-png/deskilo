// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a received original is, read from its bytes alone: neither the name nor
// a header of the platform is asked.

/** How a document stands in the table: its type and its bytes, and the reason
 * when nobody can read it. Without a reason it waits. */
export type Received = {
  type: "xml" | "pdf" | null;
  bytes: Uint8Array<ArrayBuffer> | null;
  reason: "too_large" | "empty" | "not_available" | "not_delivered" | "unknown_type" | null;
};

/** A document of which nothing usable came, for [reason]. */
export const unreadable = (reason: NonNullable<Received["reason"]>): Received => ({ type: null, bytes: null, reason });

/** The first bytes that say what a file is; a byte order mark and blank lines before them are passed over. */
const HEAD_BYTES = 1024;

/** The start of [bytes] as text, in the encoding its byte order mark names, else UTF-8. */
function head(bytes: Uint8Array): string {
  const encoding = bytes[0] === 0xff && bytes[1] === 0xfe ? "utf-16le" : bytes[0] === 0xfe && bytes[1] === 0xff ? "utf-16be" : "utf-8";
  return new TextDecoder(encoding).decode(bytes.subarray(0, HEAD_BYTES)).trimStart();
}

/** An original as it is stored: an XML and a PDF wait to be read, anything else is unreadable and keeps its bytes. */
export function receivedDocument(bytes: Uint8Array<ArrayBuffer>): Received {
  if (bytes.byteLength === 0) return unreadable("empty");
  const start = head(bytes);
  if (start.startsWith("%PDF-")) return { type: "pdf", bytes, reason: null };
  // A web page begins like an XML document and is none: a platform's error page is no invoice.
  const xml = /^<(\?xml\s|!--|[A-Za-z_])/.test(start) && !/<(!doctype\s+html|html)[\s>]/i.test(start);
  return { type: xml ? "xml" : null, bytes, reason: xml ? null : "unknown_type" };
}
