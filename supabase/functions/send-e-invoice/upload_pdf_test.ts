// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier's invoice as a PDF, uploaded by a person and asked as the app asks it: what is read of the file, what is
// refused, who may, and that no log line holds anything of the document. Nothing leaves the test.

import { assert, assertEquals } from "jsr:@std/assert@1";
import { cii, deflated, Pdf } from "../_shared/pdf_fixtures_test.ts";
import { ORIGINAL_BYTES } from "../_shared/received_document.ts";
import { toBase64 } from "../_shared/platform_client.ts";
import { handle } from "./handler.ts";
import type { TransmissionStore } from "./store.ts";

const RIGHTS = ["approveExpenses", "viewFinances"];
const NAME = "Facture Fournil 7731.pdf";
const bytes = (text: string) => new TextEncoder().encode(text);

/** Who asks, how, and what the database answers. */
interface Business {
  rights?: string[];
  owner?: boolean;
  status?: string;
  authorization?: string;
  stored?: Error;
  credentials?: { provider: string; config: Record<string, string> } | null;
}

/** Everything the runs of this file wrote to the console. */
const logged: string[] = [];

/** Asks as the app does; [body] is laid over the request. Any store call an upload has no business making is missing
 * here and would fail the test. */
async function upload(body: Record<string, unknown>, business: Business = {}) {
  const kept: Array<Parameters<TransmissionStore["storeUpload"]>[0]> = [];
  const store = {
    user: () => Promise.resolve("u1"),
    member: () => Promise.resolve({ id: "m1", status: business.status ?? "active", is_owner: business.owner ?? false, is_admin: false }),
    hasPermission: (_: string, right: string) => Promise.resolve((business.rights ?? RIGHTS).includes(right)),
    credentials: () => Promise.resolve(business.credentials ?? null),
    storeUpload: (input: Parameters<TransmissionStore["storeUpload"]>[0]) => {
      kept.push(input);
      if (business.stored !== undefined) return Promise.reject(business.stored);
      const read = input.xml !== null;
      return Promise.resolve({ delivery_id: "d1", state: read ? "waiting" : "unreadable", reason: read ? null : "no_data" });
    },
  } as unknown as TransmissionStore;
  const real = { log: console.log, info: console.info, warn: console.warn, error: console.error };
  const keep = (...parts: unknown[]) => void logged.push(parts.map(String).join(" "));
  Object.assign(console, { log: keep, info: keep, warn: keep, error: keep });
  try {
    const response = await handle(
      new Request("https://x.test/", {
        method: "POST",
        headers: { Authorization: business.authorization ?? "Bearer t" },
        body: JSON.stringify({ workspace_id: "w", action: "upload_pdf", file_name: NAME, ...body }),
      }),
      { store, fetchImpl: () => Promise.reject(new Error("an upload asks no platform")) },
    );
    return { status: response.status, answer: await response.json(), kept };
  } finally {
    Object.assign(console, real);
  }
}

/** A PDF that carries [xml] as Factur-X does. */
const facturX = async (xml: string) => new Pdf().stream(5, await deflated(xml)).named(6, "factur-x.xml", 5).end();

Deno.test("a Factur-X is read as a delivered one is and waits, whatever the settings of a platform are", async () => {
  const pdf = await facturX(cii("F-7731"));
  const settings: Array<Business["credentials"]> = [null, { provider: "fr_pa", config: { base_url: "" } }, { provider: "generic", config: {} }];
  for (const credentials of settings) {
    const { status, answer, kept } = await upload({ content_base64: toBase64(pdf) }, { credentials });
    assertEquals([status, answer], [200, { delivery_id: "d1", state: "waiting", reason: null }]);
    assertEquals(kept.length, 1);
    const { bytes: stored, ...said } = kept[0];
    assertEquals(said, { workspaceId: "w", userId: "u1", fileName: NAME, xml: cii("F-7731") });
    assertEquals(stored, pdf);
  }
});

Deno.test("a PDF without data, or a damaged one, is kept and unreadable", async () => {
  const cutShort = (await facturX(cii("F-7731"))).slice(0, 60);
  for (const pdf of [new Pdf().object(1, "<< /Type /Catalog >>").end(), cutShort, bytes("%PDF-1.7\n")]) {
    const { status, answer, kept } = await upload({ content_base64: toBase64(pdf) });
    assertEquals([status, answer], [200, { delivery_id: "d1", state: "unreadable", reason: "no_data" }]);
    assertEquals(kept.map((k) => k.xml), [null]);
  }
});

Deno.test("what is no PDF is refused with one key and not stored", async () => {
  const files = [toBase64(bytes(cii("F-7731"))), toBase64(bytes("PK\x03\x04")), "", "%%% no base64 %%%", null, 7, undefined];
  for (const content_base64 of files) {
    const { status, answer, kept } = await upload({ content_base64 });
    assertEquals([status, answer, kept.length], [400, { error: "not_a_pdf" }, 0], String(content_base64).slice(0, 20));
  }
});

Deno.test("a file as long as a delivered one may be is taken, one byte more is refused", async () => {
  const longest = new Uint8Array(ORIGINAL_BYTES + 1);
  longest.set(bytes("%PDF-1.7\n"));
  assertEquals((await upload({ content_base64: toBase64(longest.subarray(0, ORIGINAL_BYTES)) })).answer.state, "unreadable");
  const { status, answer, kept } = await upload({ content_base64: toBase64(longest) });
  assertEquals([status, answer, kept.length], [413, { error: "too_large" }, 0]);
});

Deno.test("a file whose reading takes too long is refused, not stored as unreadable, and can be sent again", async () => {
  const content_base64 = toBase64(await facturX(cii("F-7731")));
  const now = Date.now;
  let asked = 0;
  // every look at the clock is an hour after the one before
  Date.now = () => now() + 3_600_000 * asked++;
  try {
    const { status, answer, kept } = await upload({ content_base64 });
    assertEquals([status, answer, kept.length], [503, { error: "not_processed" }, 0]);
  } finally {
    Date.now = now;
  }
  assertEquals((await upload({ content_base64 })).answer.state, "waiting");
});

Deno.test("each right is needed, an owner has both, and an assistant is refused", async () => {
  const content_base64 = toBase64(await facturX(cii("F-7731")));
  for (const rights of [[], ["approveExpenses"], ["viewFinances"], ["issueInvoices", "manageIntegrations"]]) {
    const { status, answer, kept } = await upload({ content_base64 }, { rights });
    assertEquals([status, answer, kept.length], [403, { error: "not_allowed" }, 0], rights.join());
  }
  assertEquals((await upload({ content_base64 }, { rights: [], owner: true })).status, 200);
  assertEquals((await upload({ content_base64 }, { owner: true, status: "exited" })).status, 403);
  const claims = btoa(JSON.stringify({ sub: "u1", role: "authenticated", client_id: "assistant" }));
  const assistant = await upload({ content_base64 }, { authorization: "Bearer h." + claims + ".s" });
  assertEquals([assistant.status, assistant.kept.length], [403, 0]);
});

Deno.test("what the database refuses is answered with a fixed key, nothing of its words", async () => {
  const content_base64 = toBase64(await facturX(cii("F-7731")));
  const refusals: Array<[string, number, string]> = [
    ["DKN01", 403, "not_allowed"],
    ["DKI14", 409, "feature_off"],
    ["22P02", 500, "upload_failed"],
  ];
  for (const [code, status, error] of refusals) {
    const stored = Object.assign(new Error("invalid input F-7731 for " + NAME), { code });
    const got = await upload({ content_base64 }, { stored });
    assertEquals([got.status, got.answer], [status, { error }]);
  }
});

Deno.test("only the last part of a file's name is kept, without control characters", async () => {
  const content_base64 = toBase64(await facturX(cii("F-7731")));
  for (const [file_name, wanted] of [["C:\\in\\a\0b.pdf", "ab.pdf"], ["../..", ""], [undefined, ""], [7, ""], ["e".repeat(300), "e".repeat(255)]]) {
    assertEquals((await upload({ content_base64, file_name })).kept[0].fileName, wanted);
  }
});

Deno.test("nothing these runs logged holds a content, a name or a number", () => {
  assert(logged.length > 0);
  for (const line of logged) assert(!/7731|Fournil|Müller|JVBER|%PDF|no base64/.test(line), line);
});
