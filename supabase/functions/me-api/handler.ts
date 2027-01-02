// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every request of me-api: refuse what is malformed, find its operation, hand it to one of two doors. The door of DesKilo's own
// app (own.ts) passes the person's token on; the door of certified apps (apps.ts) checks who signed. No rule about who may see
// what is here: the database decides that.
import { readBoundedText } from "../_shared/body.ts";
import { refuseDelegated } from "../_shared/delegated.ts";
import { isObject } from "../_shared/encoding.ts";
import { type Args, cursorOf, isUuid, matched, type Operation, paged, type Said, typed, UNFIT } from "./contract.ts";
import { READS_AT_ONCE } from "./operations.g.ts";
import { TOGETHER_MS } from "./own.ts";

/** An app of somebody else, after its signature was checked. */
export type Signed = { connect(path: string, sent: Args): Promise<Said>; call(op: Operation, args: Args, key: string | null, origin: string | null): Promise<Said> };
export type Deps = {
  operations: Record<string, Operation>;
  /** Seconds since 1970. */
  now: () => number;
  /** What `GET /v1` says of this installation, or a refusal. */
  discovery: () => Promise<Args>;
  /** The last one: how long the database may take, in milliseconds; absent, as long as a question alone may. */
  person: (token: string, op: Operation, args: Args, key: string | null, ms?: number) => Promise<Said>;
  /** How long a read that travels with others may take, in milliseconds; absent, TOGETHER_MS. */
  readMs?: number;
  /** The operations whose body is a picture. */
  picture?: (req: Request, op: Operation, args: Args, token: string) => Promise<Said>;
  /** Absent until certified apps are built into this installation. */
  apps?: { from(req: Request, seen: { path: string; query: string; body: string; bearer: string | null; now: number }): Promise<Signed | Said> };
  /** One line for each answer: the operation and its status, never a person, a value or a token. */
  told?: (operation: string, status: number, who: "own" | "app", ms: number, more: { request_id?: string; rule?: string }) => void;
};

export const MAX_BODY_BYTES = 65_536; // not-mirrored: the request size of the function
// A token and a signature protect the answer, not the browser's rule about origins: every page may read an answer it was given.
const OPEN = { "Access-Control-Allow-Origin": "*", "Access-Control-Expose-Headers": "Retry-After, Idempotency-Replayed" };
const PREFLIGHT = {
  ...OPEN,
  "Access-Control-Allow-Methods": "GET, POST, PUT, PATCH, DELETE",
  "Access-Control-Max-Age": "86400",
  "Access-Control-Allow-Headers": "apikey, authorization, content-digest, content-type, deskilo-key, idempotency-key, signature, signature-input, x-client-info",
};

function answer(status: number, body: unknown, headers: Record<string, string> = {}): Response {
  return new Response(body === null ? null : JSON.stringify(body), {
    status,
    headers: { ...OPEN, "Cache-Control": "no-store", "Content-Type": status >= 400 ? "application/problem+json" : "application/json", ...headers },
  });
}
export function problem(status: number, code: string, more: Record<string, unknown> = {}): Response {
  return answer(status, { status, code, ...more }, more.retry_after ? { "Retry-After": String(more.retry_after) } : {});
}
/** What a door said, as the answer of the service. */
export function said({ status, body, bytes, code, replayed, ...more }: Said): Response {
  if (code) return problem(status, code, more);
  // the bytes as they are, and no browser guesses a page in them
  if (bytes) return new Response(bytes, { status, headers: { ...OPEN, "Cache-Control": "no-store", "Content-Type": "application/octet-stream", "X-Content-Type-Options": "nosniff" } });
  return answer(status, status === 204 ? null : body ?? {}, replayed ? { "Idempotency-Replayed": "true" } : {});
}

type Asked = { op: Operation; args: Args };
type Caller = { app: Signed | null; bearer: string | null; key: string | null; req: Request; started: number; ms?: number; requestId?: string };
const NONE: Said = { status: 404, code: "no_such_operation" };
const wrong = (field: string): Said => ({ status: 400, code: "bad_request", field });

/** The operation at [path], or why there is none. A fixed word beats a named part: /conversations/requests is no conversation. */
function find(operations: Record<string, Operation>, method: string, path: string): Asked | Said {
  let best: Asked | null = null, known = false;
  for (const op of Object.values(operations)) {
    const args = matched(op.path, path);
    if (!args) continue;
    known = true;
    if (op.method === method && (!best || Object.keys(args).length < Object.keys(best.args).length)) best = { op, args };
  }
  return best ?? (known ? { status: 405, code: "method_not_allowed" } : NONE);
}

/** One question: its fields, then the door that answers it. */
async function carry(found: Asked | Said, query: URLSearchParams, sent: Args, { app, bearer, key, req, started, ms, requestId }: Caller, deps: Deps): Promise<Said> {
  if (!("op" in found)) return found as Said;
  const { op, args } = found as Asked;
  if (!op.for.includes(app ? "apps" : "own")) return NONE;
  // every field in its type, and none the contract does not name for this caller
  const picture = !app && !!op.own?.picture, inAddress = picture || op.method === "GET" || op.method === "DELETE", named = new Set(Object.keys(args));
  const fields = Object.entries(op.input).filter(([, f]) => !(app ? f.own_only : f.apps_only));
  const known = new Set([...fields.map(([k]) => k), ...(op.page ? ["cursor"] : [])]);
  const given: [string, unknown, boolean][] = [
    ...[...query].map(([k, v]): [string, unknown, boolean] => [k, v, true]),
    ...Object.entries(sent).filter(([, v]) => v !== null).map(([k, v]): [string, unknown, boolean] => [k, v, false]),
  ];
  for (const [k, v, fromAddress] of given) {
    if (named.has(k) || fromAddress !== inAddress || !known.has(k)) return wrong(k.slice(0, 60));
    named.add(k);
    args[k] = v;
  }
  for (const [k, field] of fields) {
    if (!(k in args)) {
      if (field.required) return wrong(k);
      continue;
    }
    const value = typed(field, args[k], inAddress || op.path.includes(`{${k}}`));
    if (value === undefined) return wrong(k);
    args[k] = value;
  }
  if ("cursor" in args && (args.cursor = cursorOf(op, args.cursor, !app)) === undefined) return wrong("cursor");
  // whoever sends a key relies on it: where nothing is done once by it, that is said and not passed over
  if (key !== null && !(app ? op.write : Object.values(op.own?.args ?? {}).includes("$key"))) return wrong("Idempotency-Key");

  if (!app && bearer === null) return { status: 401, code: "not_signed_in" };
  if (picture && !deps.picture) return { status: 503, code: "update_needed" };
  const heard = app ? await app.call(op, args, key, req.headers.get("origin")) : picture ? await deps.picture!(req, op, args, bearer!) : await deps.person(bearer!, op, args, key, ms);
  deps.told?.(op.id, heard.status, app ? "app" : "own", Math.round(performance.now() - started), { request_id: requestId, rule: heard.rule as string | undefined });
  // who reports that nothing was answered names this number, and the log has it beside the operation and the cause
  if (requestId && heard.status >= 500) return { ...heard, request_id: requestId };
  return app ? { ...heard, body: paged(op.id, heard.body) } : heard;
}

/** What DesKilo's own app reads at one moment travels in one request. Each address is answered as if it had been asked alone, in
 * the same order, side by side; one the database holds too long is an outage for itself, and the others arrive. */
async function together(sent: Args, caller: Caller, deps: Deps): Promise<Said> {
  const { reads, ...more } = sent;
  if (caller.bearer === null) return { status: 401, code: "not_signed_in" };
  if (caller.key !== null) return wrong("Idempotency-Key");
  const right = Array.isArray(reads) && reads.length > 0 && reads.length <= READS_AT_ONCE && reads.every((r) => typeof r === "string" && r.startsWith("/v1/"));
  if (!right || Object.keys(more).length > 0) return wrong("reads");
  const answers = await Promise.all((reads as string[]).map(async (address) => {
    const url = new URL(address, "http://me"), found = find(deps.operations, "GET", url.pathname);
    const { body, ...r } = (found as Asked).op?.own?.picture ? NONE : await carry(found, url.searchParams, {}, { ...caller, ms: deps.readMs ?? TOGETHER_MS }, deps);
    return r.code ? r : { ...r, body: body ?? null };
  }));
  return { status: 200, body: { answers } };
}

/** [requestId]: the number a failure is found by, in the answer and in the log. */
export async function handle(req: Request, deps: Deps, requestId?: string): Promise<Response> {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: PREFLIGHT });
  if (refuseDelegated(req) !== null) return problem(403, "assistant_not_allowed");
  const url = new URL(req.url), path = url.pathname.replace(/^.*?\/me-api(?=\/|$)/, ""), started = performance.now();
  if (path === "/v1" && req.method === "GET") {
    const d = await deps.discovery();
    return d.code ? problem(Number(d.status), String(d.code)) : answer(200, d, { "Cache-Control": "public, max-age=300" });
  }

  // 1 · who asks, and for what: DesKilo's own app brings the person's session, an app of somebody else signs
  const bearer = /^Bearer (.+)$/.exec(req.headers.get("authorization") ?? "")?.[1] ?? null, connecting = path.startsWith("/v1/oauth/");
  const foreign = connecting || req.headers.has("signature-input") || (bearer ?? "").startsWith("dka_");
  const found = find(deps.operations, req.method, path);

  // 2 · the request itself: a small JSON object; the bytes of a picture are left to the door that takes them
  const body = !foreign && (found as Asked).op?.own?.picture ? "" : await readBoundedText(req, MAX_BODY_BYTES);
  if (body === null) return problem(413, "too_large");
  let sent: Args = {};
  if (body !== "") {
    if (!/^application\/json\b/.test(req.headers.get("content-type") ?? "")) return problem(415, "json_only");
    let read: unknown = null;
    try {
      read = JSON.parse(body, (k, v) => {
        if (UNFIT.test(k) || typeof v === "string" && UNFIT.test(v)) throw new SyntaxError("no text the database keeps");
        return v;
      });
    } catch {
      // handled: what cannot be read or kept is refused in the next line
    }
    if (!isObject(read)) return said(wrong("body"));
    sent = read;
  }
  const key = req.headers.get("idempotency-key");
  if (key !== null && !isUuid(key)) return said(wrong("Idempotency-Key"));

  // 3 · the signature of an app
  let app: Signed | null = null;
  if (foreign) {
    if (!deps.apps) return problem(503, "apps_off");
    const who = await deps.apps.from(req, { path, query: url.search, body, bearer, now: deps.now() });
    if ("status" in who) return said(who);
    app = who;
    if (connecting) return req.method === "POST" ? said(await app.connect(path, sent)) : problem(405, "method_not_allowed");
  }

  // 4 · its questions
  const caller: Caller = { app, bearer, key, req, started, requestId };
  if (!app && path === "/v1/reads" && req.method === "POST") return said(await together(sent, caller, deps));
  return said(await carry(found, url.searchParams, sent, caller, deps));
}
