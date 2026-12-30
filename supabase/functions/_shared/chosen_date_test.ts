// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invariant: a payment provider is asked only while the database allows it; a refusal and a lost answer both stop the caller, and
// a database older than the chosen date stops nobody.
import { assertEquals } from "jsr:@std/assert@1";
import { chosenDateStop } from "./chosen_date.ts";

/** A database that answers with [error] and keeps what it was asked. */
const db = (error: unknown, asked: unknown[] = []) => ({
  rpc: (fn: string, args: Record<string, unknown>) => {
    asked.push([fn, args.p_workspace_id, args.p_provider]);
    return Promise.resolve({ data: null, error });
  },
});

Deno.test("a provider is asked in real time, not on a chosen date, and not when nobody knows", async () => {
  const asked: unknown[] = [];
  assertEquals(await chosenDateStop("t", db(null, asked), "w", "mollie"), null);
  assertEquals(asked, [["refuse_payment_provider_v1", "w", "mollie"]]);
  assertEquals(await chosenDateStop("t", db({ code: "DKT05" }), "w", "mollie"), "refused");
  assertEquals(await chosenDateStop("t", db({ code: "57014" }), "w", "mollie"), "unknown");
  assertEquals(await chosenDateStop("t", db({ code: "PGRST202" }), "w", "mollie"), null);
});
