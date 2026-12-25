// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Check the connection" of a French platform: does the stored access open the account, and whose is it? The standard
// interface (AFNOR XP Z12-013) says nothing of the account's company; SUPER PDP says it in its own interface
// (https://api.superpdp.tech/openapi/superpdp.json). Every answer is read to a bound of time and size, and nothing of it
// is kept or logged.

import { type Config, type ConnectionCheck, type Fetch, join, parseJson, plain } from "./common.ts";
import { clientCredentialsToken } from "../../_shared/platform_client.ts";
import { readBoundedBytes } from "../../_shared/body.ts";

/** The longest one call may take, its answer read to the end. */
const CALL_MS = 10_000;
/** A token, a company or one entry of a search weighs a few kilobytes. */
const ANSWER_BYTES = 256 * 1024;
/** Where SUPER PDP's own interface is; its standard interface is under the same host. */
const SUPER_PDP = "https://api.superpdp.tech";

/** [fetchImpl] with its answer read within [ms], the name's resolution included, and to [ANSWER_BYTES]; a longer answer
 * comes as an empty one. */
function bounded(fetchImpl: Fetch, ms: number): Fetch {
  return (async (url: string, init: RequestInit) => {
    const signal = AbortSignal.timeout(ms);
    const ended = new Promise<never>((_, reject) =>
      signal.addEventListener("abort", () => reject(signal.reason), { once: true })
    );
    const read = async () => {
      const res = await fetchImpl(url, { ...init, signal });
      const bytes = await readBoundedBytes(res, ANSWER_BYTES, signal);
      return new Response(bytes?.length ? bytes : null, { status: res.status });
    };
    return await Promise.race([read(), ended]);
  }) as Fetch;
}

/** Why an answer with [status] is no connection. */
function refusal(status: number): ConnectionCheck {
  const reason = status === 401 || status === 403
    ? "access_refused"
    : status >= 500 || status === 408 || status === 429
    ? "not_reachable"
    : "unexpected_answer";
  return { ok: false, reason, httpStatus: status };
}

/** The company SUPER PDP's [body] describes; an answer with neither a name nor a number is not one. */
function companyOf(body: Record<string, unknown>): ConnectionCheck {
  const companyName = plain(body.formal_name, 200) || plain(body.trade_name, 200) || null;
  const companyNumber = plain(body.number, 40) || null;
  if (companyName === null && companyNumber === null) return { ok: false, reason: "unexpected_answer" };
  return {
    ok: true,
    companyName,
    companyNumber,
    register: body.number_scheme !== "sandbox",
    live: body.env === "production" ? true : body.env === "sandbox" ? false : null,
  };
}

/** Fetches a token with the stored access and uses it once: for the account's company with SUPER PDP, for a search of one
 * received invoice with any other platform, since the health address of the standard proves nothing about the access.
 * [callMs] bounds each of the two calls. */
export async function checkFrPa(cfg: Config, fetchImpl: Fetch, callMs = CALL_MS): Promise<ConnectionCheck> {
  const call = bounded(fetchImpl, callMs);
  try {
    const token = await clientCredentialsToken(cfg, call);
    if (token instanceof Response) {
      // a client the token address does not know is answered 400 or 401 (RFC 6749, 5.2)
      return token.status === 400 ? { ok: false, reason: "access_refused", httpStatus: 400 } : refusal(token.status);
    }
    const headers = { "Authorization": `Bearer ${token}`, "Accept": "application/json" };
    if (new URL(cfg.base_url).origin === SUPER_PDP) {
      const res = await call(join(SUPER_PDP, "v1.beta/companies/me"), { method: "GET", headers });
      return res.ok ? companyOf(parseJson(await res.text())) : refusal(res.status);
    }
    const res = await call(join(cfg.base_url, "v1/flows/search"), {
      method: "POST",
      headers: { ...headers, "Content-Type": "application/json" },
      body: JSON.stringify({ where: { flowDirection: ["In"], flowType: ["SupplierInvoice"], ackStatus: "Ok" }, limit: 1 }),
    });
    if (!res.ok) return refusal(res.status);
    return Array.isArray(parseJson(await res.text()).results)
      ? { ok: true, companyName: null, companyNumber: null, register: false, live: null }
      : { ok: false, reason: "unexpected_answer" };
  } catch {
    // handled: no connection, no answer in time, or an address that is not allowed; its own words may hold the address
    return { ok: false, reason: "not_reachable" };
  }
}
