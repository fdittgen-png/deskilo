// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the French platform says of a flow it was sent, read by the published description of its interface: the answers
// here are built from that description.

import { assertEquals } from "jsr:@std/assert@1";
import { statusFrPa } from "./fr_pa.ts";

const cfg = { base_url: "https://pa.test/api", token_url: "https://pa.test/token", client_id: "c", client_secret: "s" };

/** The connector's reading of a flow whose acknowledgement is [acknowledgement]. */
function read(acknowledgement: unknown) {
  return statusFrPa(cfg, "FL-7", ((input: string | URL | Request) =>
    Promise.resolve(Response.json(
      String(input) === cfg.token_url
        ? { access_token: "at", token_type: "Bearer", expires_in: 300 }
        : { flowId: "FL-7", trackingId: "F-1", name: "F-1.xml", flowSyntax: "CII", acknowledgement },
    ))) as typeof fetch);
}

/** What the receipt keeps of the acknowledgement. */
const kept = (back: { receipt: Record<string, unknown> }) =>
  back.receipt.acknowledgement as { status: string; reasons?: Array<Record<string, string>> } | undefined;

/** One detail of an acknowledgement, at level Error unless [more] says otherwise. */
const detail = (reasonCode: string, more: Record<string, unknown> = {}) => ({
  item: "F-1.xml",
  level: "Error",
  reasonCode,
  reasonMessage: "said of " + reasonCode,
  ...more,
});

Deno.test("Error: the document is refused, with the reasons of level Error", async () => {
  const back = await read({
    status: "Error",
    details: [detail("InvalidSchema"), detail("OtherTechnicalError", { level: "Warning" }), detail("FlowTypeError")],
  });
  assertEquals([back.status, back.pending, back.httpStatus, back.externalId], ["rejected", undefined, undefined, "FL-7"]);
  assertEquals(back.receipt, {
    flowId: "FL-7",
    flowStatus: "",
    acknowledgement: {
      status: "Error",
      reasons: [
        { item: "F-1.xml", reasonCode: "InvalidSchema", reasonMessage: "said of InvalidSchema" },
        { item: "F-1.xml", reasonCode: "FlowTypeError", reasonMessage: "said of FlowTypeError" },
      ],
    },
  });
  assertEquals(back.detail, "InvalidSchema: said of InvalidSchema (F-1.xml); FlowTypeError: said of FlowTypeError (F-1.xml)");
});

Deno.test("Error: the reasons are bounded plain text, and a refusal without any stays one", async () => {
  const long = await read({
    status: "Error",
    details: [
      detail("Own\ncode\x00", { item: 7, reasonMessage: "x\x1b[31m".repeat(5000) }),
      "no detail",
      null,
      ...Array.from({ length: 500 }, () => detail("FlowTypeError")),
    ],
  });
  const reasons = kept(long)?.reasons ?? [];
  assertEquals([reasons.length, reasons[0].item, reasons[0].reasonCode, reasons[0].reasonMessage.length], [20, "", "Own code", 500]);
  assertEquals(/\p{Cc}/v.test(Object.values(reasons[0]).join("") + long.detail), false);
  assertEquals(long.detail.length, 500);
  for (const details of [undefined, "text", {}, [detail("FlowTypeError", { level: "Warning" })]]) {
    const back = await read({ status: "Error", details });
    assertEquals([back.status, back.pending, kept(back)?.reasons], ["rejected", undefined, []]);
  }
});

Deno.test("Ok: the platform took it, which is no verdict on the document", async () => {
  const back = await read({ status: "Ok" });
  assertEquals(back.pending, true);
  assertEquals(back.receipt, { flowId: "FL-7", flowStatus: "", acknowledgement: { status: "Ok" } });
});

Deno.test("Pending, an unknown word or none: no verdict", async () => {
  for (const acknowledgement of [{ status: "Pending" }, { status: "error" }, { status: "Accepted" }, { status: ["Error"] }, {}, "Error", null, undefined]) {
    const back = await read(acknowledgement);
    assertEquals([back.status, back.pending, kept(back)?.reasons], ["accepted", true, undefined], JSON.stringify(acknowledgement));
  }
  assertEquals(kept(await read({ status: "z".repeat(9000) })), { status: "z".repeat(64) });
  assertEquals(kept(await read({})), undefined); // nothing said replaces nothing kept
});
