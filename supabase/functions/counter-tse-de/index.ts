// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 (CS7, slice 2) -- the German till's TSE endpoint. The cashier's own access token asks for the sale's
// transaction (their rights, checked by the database); the service role reads the business's fiskaly secrets and
// records what the TSE answered.
import { createClient } from "npm:@supabase/supabase-js@2.121.0";
import { env as readEnv, KEYS } from "../_shared/config.ts";
import { guard } from "../_shared/serve.ts";
import { type AsCashier, handle } from "./handler.ts";

const url = readEnv(KEYS.supabaseUrl)!;
const anonKey = readEnv(KEYS.supabaseAnonKey) ?? "";
const supabase = createClient(url, readEnv(KEYS.supabaseServiceRoleKey)!);

/** A database function called as the cashier: their bearer and the installation's public key. */
const asCashier: AsCashier = async (fn, args, bearer) => {
  const res = await fetch(`${url}/rest/v1/rpc/${fn}`, {
    method: "POST",
    headers: { apikey: anonKey, authorization: `Bearer ${bearer}`, "content-type": "application/json" },
    body: JSON.stringify(args),
    signal: AbortSignal.timeout(15000),
  });
  return { status: res.status, body: await res.json() };
};

Deno.serve(guard("counter-tse-de", (req, requestId) =>
  handle(req, {
    rpc: (fn, args) => supabase.rpc(fn, args),
    asCashier,
    fetchImpl: fetch,
    newId: () => crypto.randomUUID(),
  }, requestId)
));
