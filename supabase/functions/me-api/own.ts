// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The door of DesKilo's own app: the person's own token, handed on to the functions the app has always used. No other credential
// is here, and no rule: who may see or do something is decided by the database, and what it answers is handed on as it is.
import type { Args, Operation, Said } from "./contract.ts";

const STATUS: Record<string, number> = { DKN01: 403, DKN02: 400, DKN03: 403, DKN04: 404, DK409: 409, DKG07: 409, DKG30: 409, "42501": 403, "22023": 400 };
const WORD: Record<string, string> = { DK409: "changed_meanwhile", DKG07: "key_reused", DKG30: "key_reused" };
// the server stopped, undid everything or lost its database: nothing the person did wrong
const OUTAGE = /^(08|40|53|57|58|XX)/;
/** How long the database may take before the app is told that it did not answer. */
export const DATABASE_MS = 10_000;
/** The same for a read that travels with others: short enough that what the others said still arrives before anybody in between
 * gives the whole request up. */
export const TOGETHER_MS = 6_000;

export type OwnDeps = { rest: string; anonKey: string; fetch: typeof fetch };

const at = (args: Args, path: string): unknown => path.split(".").reduce<unknown>((v, k) => (v as Args | null | undefined)?.[k], args) ?? null;

export function ownDoor({ rest, anonKey, fetch }: OwnDeps) {
  return async function person(token: string, op: Operation, args: Args, key: string | null, ms = DATABASE_MS): Promise<Said> {
    const own = op.own!;
    const sent: Args = {};
    for (const [name, path] of Object.entries(own.args ?? {})) {
      const value = path === null ? null : path === "$key" ? key : at(args, path.replace(/\?$/, ""));
      if (path === "$key" && value === null) return { status: 400, code: "idempotency_key_required" };
      if (value !== null || !path?.endsWith("?")) sent[name] = value;
    }
    let r: Response, answer: unknown;
    try {
      r = await fetch(`${rest}/rpc/${own.rpc}`, {
        method: "POST",
        body: JSON.stringify(sent),
        signal: AbortSignal.timeout(ms),
        headers: { apikey: anonKey, Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      });
      const text = await r.text();
      answer = text === "" ? null : JSON.parse(text);
    } catch {
      // handled: no answer in time, or not the database's; said as an outage. What was sent with a key can be sent again.
      return { status: 503, code: "server_error" };
    }
    if (r.ok) return shaped(op, own, r.status, answer);
    const failed = (answer ?? {}) as { code?: unknown; message?: unknown; details?: unknown; hint?: unknown };
    const rule = typeof failed.code === "string" ? failed.code : "";
    if (r.status === 401 || rule.startsWith("PGRST30")) return { status: 401, code: "not_signed_in" };
    if (rule === "PGRST202") return { status: 503, code: "update_needed" }; // this database is older than this service
    if (!/^[0-9A-Z]{5}$/.test(rule) || OUTAGE.test(rule)) return { status: 500, code: "server_error", ...(rule ? { rule } : {}) };
    // what Postgres itself says of a value (classes 22 and 23) quotes it, or the whole row; 22023 is a word of the project
    const words = /^2[23]/.test(rule) && rule !== "22023" ? {} : { message: failed.message, details: failed.details ?? undefined, hint: failed.hint ?? undefined };
    return { status: STATUS[rule] ?? 422, code: WORD[rule] ?? "refused", rule, ...words };
  };
}

/** What the function answered, as it is. Rows become a list with the place where the next ones begin, a single value gets its name. */
function shaped(op: Operation, own: NonNullable<Operation["own"]>, status: number, answer: unknown): Said {
  if (own.value) return { status: op.status ?? 200, body: { [own.value]: answer } };
  if (status === 204 || answer === null) return { status: 204 };
  if (!Array.isArray(answer)) return { status: op.status ?? 200, body: answer };
  const last = answer.at(-1) as Args | undefined, more = own.page && last && answer.length >= own.page.size;
  return { status: 200, body: { items: answer, next: more ? Object.fromEntries(Object.entries(own.page!.from).map(([k, f]) => [k, String(last[f])])) : null } };
}
