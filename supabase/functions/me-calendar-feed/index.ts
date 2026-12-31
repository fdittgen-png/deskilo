// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M2 -- me-calendar-feed: verify_jwt OFF, because a calendar client sends no token; the address in the path is the
// authority, and only me_calendar_feed_read_v1 knows it (as a hash). The decisions are in handler.ts.
import { env as readEnv, KEYS } from "../_shared/config.ts";
import { createClient } from "npm:@supabase/supabase-js@2.121.0";
import { describeError, logLine } from "../_shared/log.ts";
import { guard } from "../_shared/serve.ts";
import { type Feed, handle } from "./handler.ts";

const FN = "me-calendar-feed";

const supabase = createClient(readEnv(KEYS.supabaseUrl)!, readEnv(KEYS.supabaseServiceRoleKey)!);

async function read(address: string): Promise<Feed | null> {
  const { data, error } = await supabase.rpc("me_calendar_feed_read_v1", { p_token: address });
  if (error) {
    logLine("error", FN, "unavailable", { error: describeError(error) });
    throw new Error("unavailable");
  }
  return (data as Feed | null) ?? null;
}

if (import.meta.main) Deno.serve(guard(FN, (req) => handle(req, { read, now: () => new Date() })));
