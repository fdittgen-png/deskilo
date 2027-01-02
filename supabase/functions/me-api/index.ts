// SPDX-License-Identifier: AGPL-3.0-or-later
//
// me-api: the one service the Me space asks. verify_jwt OFF: the person's own token is checked by the database that receives it, and
// certified apps, which come later, bring no token of this project. Stateless: nothing is kept between two requests, so any number
// of copies answer side by side.
import { KEYS, requiredEnv } from "../_shared/config.ts";
import { describeError, logLine } from "../_shared/log.ts";
import { guard } from "../_shared/serve.ts";
import { type Deps, handle, problem } from "./handler.ts";
import { operations } from "./operations.g.ts";
import { ownDoor } from "./own.ts";

const FN = "me-api";
export const CONTRACT = "1.0";

export function deps(): Deps {
  const url = requiredEnv(KEYS.supabaseUrl), anonKey = requiredEnv(KEYS.supabaseAnonKey);
  return {
    operations,
    now: () => Math.floor(Date.now() / 1000),
    discovery: () => Promise.resolve({ service: "deskilo-me", contract: CONTRACT, apps: "off" }),
    person: ownDoor({ rest: `${url}/rest/v1`, anonKey, fetch }),
    told: (operation, status, who, ms, { request_id, rule }) => logLine(status >= 500 ? "error" : "info", FN, "answered", { operation, status, who, ms, rule }, request_id),
  };
}

if (import.meta.main) {
  const d = deps();
  Deno.serve(guard(FN, (req, requestId) =>
    handle(req, d, requestId).catch((e) => {
      // handled: a mistake of this service, said in the words of its own contract
      logLine("error", FN, "unexpected", { error: describeError(e) }, requestId);
      return problem(500, "server_error", { request_id: requestId });
    })));
}
