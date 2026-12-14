// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4931 -- a till board's German sale: its draft syncs the transaction its first line started, a basket waiting for its
// payment's outcome is cancelled at the TSE and drafted once more, and a finalize the TSE has not signed is signed once
// and sent once more. Any other command, or a board without the TSE function, is sent as it is.
import { assertEquals } from "jsr:@std/assert@1";
import { ExactDecimal } from "../_shared/exact_json.ts";
import { withTse } from "./tse.ts";

const WS = "00000000-0000-4000-8000-000000000101";
const RECEIPT = "00000000-0000-4000-8000-000000000301";

/** The board's command answered [answers] in turn; every send and every call to the TSE kept. */
function board(answers: unknown[]) {
  const sent: number[] = [];
  const asked: Record<string, unknown>[] = [];
  let n = 0;
  const send = () => {
    sent.push(n);
    return Promise.resolve(Response.json(answers[Math.min(n++, answers.length - 1)]));
  };
  const tse = (body: Record<string, unknown>) => {
    asked.push(body);
    return Promise.resolve();
  };
  return { sent, asked, send, tse };
}

const refusedWith = (code: string, reason: string) => ({ ok: false, reason: "refused", code, detail: JSON.stringify({ reason }) });
const draftCall = { p_workspace_id: WS, p_receipt_id: RECEIPT, p_expected_revision: new ExactDecimal("2") };

Deno.test("a draft whose first line started the transaction syncs it at the TSE, once", async () => {
  const b = board([{ ok: true, result: { receipt_id: RECEIPT, revision: 1, tse: { receipt_id: RECEIPT, action: "sync" } } }]);
  const res = await withTse("draft", WS, draftCall, "bearer", b.tse, b.send);
  assertEquals((await res.json()).ok, true);
  assertEquals(b.asked, [{ workspace_id: WS, lifecycle: { receipt_id: RECEIPT, action: "sync" } }]);
  assertEquals(b.sent.length, 1);
});

Deno.test("a basket waiting for its payment's outcome is cancelled at the TSE and drafted once more", async () => {
  const b = board([refusedWith("DKL03", "tse_paying"), { ok: true, result: { receipt_id: RECEIPT } }]);
  const res = await withTse("draft", WS, draftCall, "bearer", b.tse, b.send);
  assertEquals((await res.json()).ok, true);
  assertEquals(b.asked, [{ workspace_id: WS, lifecycle: { receipt_id: RECEIPT, action: "cancel" } }]);
  assertEquals(b.sent.length, 2);
});

Deno.test("a sale the TSE has not signed is signed once with the board's tenders, and finalized once more", async () => {
  const b = board([refusedWith("DKL01", "tse_unsigned")]);
  const call = { ...draftCall, p_tenders: [{ kind: "cash", amount_minor: new ExactDecimal("238") }] };
  const res = await withTse("finalize", WS, call, "bearer", b.tse, b.send);
  assertEquals((await res.json()).code, "DKL01", "still unsigned, the second refusal is the answer");
  assertEquals(b.asked, [{ workspace_id: WS, receipt_id: RECEIPT, revision: 2, tenders: [{ kind: "cash", amount_minor: 238 }] }]);
  assertEquals(b.sent.length, 2, "never a loop");
});

Deno.test("another refusal, another command, or no TSE function: sent as it is", async () => {
  for (const [op, answer] of [["finalize", refusedWith("DKL06", "tender_sum")], ["catalogue", { ok: true, result: {} }]] as const) {
    const b = board([answer]);
    await withTse(op, WS, draftCall, "bearer", b.tse, b.send);
    assertEquals([b.asked.length, b.sent.length], [0, 1]);
  }
  const b = board([refusedWith("DKL01", "tse_unsigned")]);
  await withTse("finalize", WS, draftCall, "bearer", undefined, b.send);
  assertEquals(b.sent.length, 1);
});
