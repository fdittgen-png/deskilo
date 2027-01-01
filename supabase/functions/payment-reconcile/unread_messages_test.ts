// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invariant: the mark that messages of a provider cannot be read goes once the access of the business is whole, its own or
// the installation's, as the provider's webhook judges it, and not before; a store that does not answer changes nothing.
import { assertEquals } from "jsr:@std/assert@1";
import { clearReadableAgain, readsMessages } from "./unread_messages.ts";
import type { Db } from "./index.ts";

type Row = Record<string, unknown>;

/** The marks that are left of [marks], where [stored] holds the access of each business; null: the store does not answer. */
async function left(marks: string[], stored: Record<string, Row | null>, env: Record<string, string> = {}, error: unknown = null): Promise<string[]> {
  let now = marks;
  const service = {
    rpc: (fn: string, args: Row) => {
      if (fn === "payment_messages_unread_list_v1") {
        const data = marks.map((m) => ({ workspace_id: m.split(" ")[0], provider: m.split(" ")[1] }));
        return Promise.resolve({ data: error ? null : data, error });
      }
      assertEquals([fn, args.p_unread], ["payment_messages_unread_v1", false]);
      now = now.filter((m) => m !== `${args.p_workspace_id} ${args.p_provider}`);
      return Promise.resolve({ data: true, error: null });
    },
  } as unknown as Db;
  await clearReadableAgain("t", service, (name) => env[name], (_, workspace) => Promise.resolve(stored[workspace]));
  return now;
}

Deno.test("the mark goes with the access of the business or of the installation, and stays while a part is missing", async () => {
  const marks = ["a stripe", "b stripe", "c mollie", "d mollie", "e paypal", "f paypal", "g stripe"];
  const stored = {
    a: { webhook_secret: "whsec", secret_key: "sk" },
    b: { webhook_secret: "whsec" },
    c: { api_key: "live_1" },
    d: {},
    e: { client_id: "id", secret: "s", webhook_id: "WH" },
    f: { client_id: "id", secret: "s" },
    g: null,
  };
  assertEquals(await left(marks, stored), ["b stripe", "d mollie", "f paypal", "g stripe"]);
  assertEquals(await left(marks, stored, { MOLLIE_API_KEY: "live_2", PAYPAL_WEBHOOK_ID: "WH-2" }), ["b stripe", "g stripe"]);
  assertEquals(readsMessages("wero", { api_key: "live_1" }, () => undefined), true);
});

Deno.test("a server that does not know the marks, or does not answer, changes nothing", async () => {
  for (const error of [{ code: "PGRST202" }, { message: "down" }]) assertEquals(await left(["a stripe"], { a: {} }, {}, error), ["a stripe"]);
});
