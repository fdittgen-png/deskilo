// SPDX-License-Identifier: AGPL-3.0-or-later
//
// send-e-invoice -- the `check_connection` action. Whoever manages the integrations asks whether the stored access opens
// the platform's account, and whose account it is, before anything is sent or received through it. Nothing is stored.

import type { Action } from "../common.ts";
import { configForDestination, json, missingFor } from "../common.ts";
import { check } from "../connectors.ts";
import type { ConnectionCheck } from "../connectors/common.ts";
import type { TransmissionStore } from "../store.ts";
import { logLine } from "../../_shared/log.ts";

/** Whether the account's company is this business: null when its number is no register's, or when nothing can be compared. */
async function numberMatches(
  store: TransmissionStore,
  workspaceId: string,
  found: Extract<ConnectionCheck, { ok: true }>,
): Promise<boolean | null> {
  if (!found.register || found.companyNumber === null) return null;
  try {
    return await store.ownCompany(workspaceId, found.companyNumber);
  } catch {
    // the error's own words may hold the number: the line says only that there was no comparison
    logLine("warn", "send-e-invoice", "company_not_compared");
    return null;
  }
}

/** Answers {ok, company_name, company_number, live, number_matches}, each null where nobody can say; without a
 * connection ok is false and `error` is a fixed key: access_refused, not_reachable or unexpected_answer. */
export const check_connection: Action = async (ctx) => {
  const { store, fetchImpl, workspaceId, mayManage, credentials, fullCfg } = ctx;
  if (!mayManage) return json({ error: "not allowed to manage the integrations of this workspace" }, 403);
  const provider = credentials?.provider ?? "generic";
  const cfg = configForDestination(fullCfg, "government");
  const missing = missingFor(cfg, "prod", provider);
  if (missing.length > 0) return json({ error: "not_configured", missing }, 409);
  const found = await check(provider, cfg, fetchImpl);
  if (found === null) return json({ error: "check_not_supported" }, 409);
  if (!found.ok) {
    logLine("info", "send-e-invoice", "connection_check_failed", { reason: found.reason, status: found.httpStatus });
    return json({
      ok: false,
      error: found.reason,
      company_name: null,
      company_number: null,
      live: null,
      number_matches: null,
    });
  }
  return json({
    ok: true,
    company_name: found.companyName,
    company_number: found.companyNumber,
    live: found.live,
    number_matches: await numberMatches(store, workspaceId, found),
  });
};
