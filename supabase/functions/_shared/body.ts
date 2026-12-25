// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5160 — a request body read no further than its byte limit. `req.text()`
// buffers the whole body before anything can be measured, and a missing or
// false `content-length` says nothing of what follows; this reader counts
// the bytes as they arrive and stops, cancelling the stream, at the first
// one past the limit. The limit is in bytes of UTF-8, never in characters.
// Moved here from deskilo-mcp (#2393), which uses it too.

/** The body of [req] as bytes, or null once it passes [maxBytes]: a request's
 * declared length past the limit is refused before reading, a body that sends
 * more than it declared (or declares nothing) at the first byte too many. Of a
 * response only the bytes count: its header can weigh the compressed body, or
 * be wrong, and a document would be given up unread. An aborted [signal]
 * cancels the read and throws its reason. [arrived] hears the size of each
 * part, those of a body that does not come whole included. */
export async function readBoundedBytes(
  req: Request | Response,
  maxBytes: number,
  signal?: AbortSignal,
  arrived?: (bytes: number) => void,
): Promise<Uint8Array<ArrayBuffer> | null> {
  const declared = req instanceof Request ? Number(req.headers.get("content-length") ?? "0") : 0;
  const reader = req.body?.getReader();
  const cancel = () => {
    if (!reader) return;
    void reader.cancel().catch(() => {
      // handled: the stream is dropped either way
    });
  };
  if (Number.isFinite(declared) && declared > maxBytes) {
    cancel();
    return null;
  }
  if (!reader) return new Uint8Array(0);
  signal?.addEventListener("abort", cancel, { once: true });
  try {
    signal?.throwIfAborted();
    const chunks: Uint8Array[] = [];
    let size = 0;
    while (true) {
      const { value, done } = await reader.read();
      signal?.throwIfAborted();
      if (done) break;
      size += value.byteLength;
      arrived?.(value.byteLength);
      if (size > maxBytes) {
        cancel();
        return null;
      }
      chunks.push(value);
    }
    const bytes = new Uint8Array(size);
    let offset = 0;
    for (const chunk of chunks) {
      bytes.set(chunk, offset);
      offset += chunk.byteLength;
    }
    return bytes;
  } finally {
    signal?.removeEventListener("abort", cancel);
    reader.releaseLock();
  }
}

/** The body of [req] decoded as UTF-8, or null once it passes [maxBytes]
 * ([readBoundedBytes]). */
export async function readBoundedText(
  req: Request,
  maxBytes: number,
  signal?: AbortSignal,
): Promise<string | null> {
  const bytes = await readBoundedBytes(req, maxBytes, signal);
  return bytes === null ? null : new TextDecoder().decode(bytes);
}
