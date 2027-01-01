// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5160 — the byte-limit cases every function that reads a bounded body
// answers the same way, registered from each function's own index_test.ts:
// a multi-byte body exactly at the limit goes on, one byte over is refused,
// with or without a length header, whole or in chunks, and a refused body
// starts nothing (no database call) and is not read to its end.
import { assertEquals } from "jsr:@std/assert@1.0.19";

const encoder = new TextEncoder();

/** [base] as JSON whose UTF-8 weight is exactly [bytes], [field] padded
 * with "é" (two bytes, one UTF-16 unit): the characters count less than
 * the bytes, so a limit counted in characters would let it through. */
export function jsonOfBytes(
  base: Record<string, unknown>,
  field: string,
  bytes: number,
): string {
  const empty = encoder.encode(JSON.stringify({ ...base, [field]: "" }))
    .byteLength;
  const room = bytes - empty;
  if (room < 0) throw new Error("the base body is over the size asked for");
  const pad = "é".repeat(Math.floor(room / 2)) + "a".repeat(room % 2);
  const text = JSON.stringify({ ...base, [field]: pad });
  assertEquals(encoder.encode(text).byteLength, bytes);
  return text;
}

/** A body sent in chunks of [chunk] bytes with no length header, and how
 * many chunks the function pulled and whether it cancelled the rest. */
export function chunked(text: string, chunk = 64 * 1024) {
  const bytes = encoder.encode(text);
  const seen = { pulled: 0, cancelled: false };
  let offset = 0;
  const body = new ReadableStream<Uint8Array>({
    pull(controller) {
      if (offset >= bytes.byteLength) return controller.close();
      seen.pulled++;
      controller.enqueue(bytes.slice(offset, offset + chunk));
      offset += chunk;
    },
    cancel() {
      seen.cancelled = true;
    },
  });
  return { body, seen, chunks: Math.ceil(bytes.byteLength / chunk) };
}

export type BodyLimitSubject = {
  /** The function's name, in the test names. */
  name: string;
  /** The limit the function reads to, in bytes. */
  maxBytes: number;
  /** A body the function accepts, and the free-text field to pad. */
  body: Record<string, unknown>;
  field: string;
  /** Runs [req] through a fresh harness: its status and how many database
   * calls it made. */
  run: (req: Request) => Promise<{ status: number; calls: number }>;
};

const post = (body: BodyInit, headers: Record<string, string> = {}) =>
  new Request("http://localhost/fn", {
    method: "POST",
    headers: { Authorization: "Bearer user", ...headers },
    body,
  });

/** Registers the four byte-limit cases of [s]. */
export function bodyLimitCases(s: BodyLimitSubject) {
  Deno.test(`#5160 ${s.name}: a multi-byte body exactly at the limit goes on`, async () => {
    const text = jsonOfBytes(s.body, s.field, s.maxBytes);
    const res = await s.run(
      post(text, { "content-length": String(s.maxBytes) }),
    );
    assertEquals(res.calls > 0, true);
  });

  Deno.test(`#5160 ${s.name}: one byte over is refused and starts nothing`, async () => {
    const text = jsonOfBytes(s.body, s.field, s.maxBytes + 1);
    // Fewer characters than the limit: only a count in bytes refuses it.
    assertEquals(text.length < s.maxBytes, true);
    const res = await s.run(
      post(text, { "content-length": String(s.maxBytes + 1) }),
    );
    assertEquals(res, { status: 400, calls: 0 });
  });

  Deno.test(`#5160 ${s.name}: a body with no length header is still bounded`, async () => {
    const text = jsonOfBytes(s.body, s.field, s.maxBytes + 1);
    const req = post(text);
    assertEquals(req.headers.get("content-length"), null);
    assertEquals(await s.run(req), { status: 400, calls: 0 });
    // A header that understates the body is not believed either.
    assertEquals(
      await s.run(post(text, { "content-length": "10" })),
      { status: 400, calls: 0 },
    );
  });

  Deno.test(`#5160 ${s.name}: a chunked body stops at the limit, the rest unread`, async () => {
    const big = jsonOfBytes(s.body, s.field, s.maxBytes * 2);
    // Chunks of a quarter of the limit: the limit falls inside the stream.
    const chunk = Math.max(1, Math.floor(s.maxBytes / 4));
    const sent = chunked(big, chunk);
    assertEquals(await s.run(post(sent.body)), { status: 400, calls: 0 });
    assertEquals(sent.seen.cancelled, true);
    assertEquals(sent.seen.pulled < sent.chunks, true);
    // The same body at the limit, in chunks, goes on.
    const fits = chunked(jsonOfBytes(s.body, s.field, s.maxBytes), chunk);
    assertEquals((await s.run(post(fits.body))).calls > 0, true);
  });
}
