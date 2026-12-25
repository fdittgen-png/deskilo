// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5160 — the bounded reader: UTF-8 bytes counted as they arrive, a stream
// cancelled at the first byte too many, a declared length past the limit
// refused before reading, an aborted read cancelled.
import { assertEquals, assertRejects } from "jsr:@std/assert@1";
import { readBoundedBytes, readBoundedText } from "./body.ts";
import { chunked } from "./testing/body_limit_cases.ts";

const post = (body: BodyInit | null, headers: Record<string, string> = {}) =>
  new Request("http://localhost/fn", { method: "POST", headers, body });

Deno.test("a body within the limit is read whole, as UTF-8", async () => {
  // "é" is two bytes: four characters, six bytes.
  assertEquals(await readBoundedText(post("abéé"), 6), "abéé");
  assertEquals(await readBoundedText(post("abéé"), 5), null);
  assertEquals(await readBoundedText(post(null), 6), "");
});

Deno.test("a declared length past the limit is refused before any byte is read", async () => {
  const sent = chunked("x".repeat(100), 10);
  assertEquals(
    await readBoundedBytes(post(sent.body, { "content-length": "100" }), 50),
    null,
  );
  assertEquals(sent.seen.pulled <= 1, true);
  assertEquals(sent.seen.cancelled, true);
});

Deno.test("a stream with no length stops at the first chunk past the limit", async () => {
  const sent = chunked("x".repeat(100), 10);
  assertEquals(await readBoundedBytes(post(sent.body), 35), null);
  assertEquals(sent.seen.pulled < 10, true);
  assertEquals(sent.seen.cancelled, true);
  // The same stream within the limit is read to its end.
  const fits = chunked("x".repeat(100), 10);
  assertEquals((await readBoundedBytes(post(fits.body), 100))?.byteLength, 100);
});

Deno.test("an aborted read cancels the stream and throws; the next request reads", async () => {
  const controller = new AbortController();
  controller.abort(new Error("deadline"));
  const sent = chunked("x".repeat(100), 10);
  await assertRejects(
    () => readBoundedText(post(sent.body), 1000, controller.signal),
    Error,
    "deadline",
  );
  assertEquals(
    await readBoundedText(post("ok"), 1000, new AbortController().signal),
    "ok",
  );
});

Deno.test("a response is measured by the bytes that arrive, never by the length it declares", async () => {
  const answer = (text: string, declared: string) =>
    new Response(chunked(text, 10).body, { headers: { "content-length": declared } });
  // declares little, sends much
  assertEquals(await readBoundedBytes(answer("x".repeat(100), "5"), 50), null);
  // declares much, sends little
  assertEquals((await readBoundedBytes(answer("x".repeat(20), "9000"), 50))?.byteLength, 20);
});
