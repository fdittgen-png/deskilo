// SPDX-License-Identifier: AGPL-3.0-or-later
//
// business-outbox -- sends the messages of this server's businesses to businesses on other servers.
//
// Two callers. The database job (`business_outbox_tick`) with the shared secret from Vault in `x-deskilo-outbox-secret`, or the
// exact service credential: sends what is due. And a signed-in person who opens an invitation or agrees to one: those two talk
// to the other server while the person waits. What the person may do is asked with their own session; the service role only
// takes and books messages.
//
// Each message is taken under a lease, already signed, and sent byte for byte: no redirect, only a public https address, ten
// seconds. The answer goes back with the lease; the database decides what it means and when to try again. Several messages are
// sent side by side, and the database hands out at most two at a time for one server, so a silent one holds up nobody else.

import { readBoundedBytes } from "../_shared/body.ts";
import { env as readEnv, KEYS } from "../_shared/config.ts";
import { preflight } from "../_shared/cors.ts";
import { refuseDelegated } from "../_shared/delegated.ts";
import { describeError, logLine } from "../_shared/log.ts";
import { ok, refuse, refuseDb } from "../_shared/respond.ts";
import { safeFetch } from "../_shared/safe_fetch.ts";
import { sameSecret } from "../_shared/same_secret.ts";
import { type Began, guardJob, notScheduled } from "../_shared/serve.ts";
import { createClient } from "npm:@supabase/supabase-js@2.121.0";

const FN = "business-outbox";

export const OUTBOX_SECRET_HEADER = "x-deskilo-outbox-secret";
/** The longest one server may take to answer. */
export const SEND_TIMEOUT_MS = 10_000;
/** How many messages are under way at once. */
export const WORKERS = 8; // not-mirrored: a run's own width
/** No message is taken once a run has lasted this long. */
export const RUN_BUDGET_MS = 45_000;
/** A lease outlives the longest send, so it never lapses under one. */
export const LEASE_SECONDS = 60;
/** The most that is read of an answer: a card and a random number. */
const MAX_ANSWER_BYTES = 65536; // not-mirrored: the answer size of the function
const MAX_REQUEST_BYTES = 16384; // not-mirrored: the request size of the function

type Row = Record<string, unknown>;
type DbError = { code?: string; message?: string };

export type Db = {
  rpc: (fn: string, args: Row) => PromiseLike<{ data: unknown; error: DbError | null }>;
};

export type Deps = {
  /** The service role: takes and books messages. */
  service: () => Db;
  /** The database as the person who asks. */
  person: (authorization: string) => Db;
  env: (name: string) => string | undefined;
  /** Checked: public https addresses, no redirect. */
  fetch: typeof fetch;
  now: () => number;
};

const defaultDeps: Deps = {
  service: () => createClient(readEnv(KEYS.supabaseUrl)!, readEnv(KEYS.supabaseServiceRoleKey)!) as unknown as Db,
  person: (authorization) =>
    createClient(readEnv(KEYS.supabaseUrl)!, readEnv(KEYS.supabaseAnonKey)!, {
      global: { headers: { Authorization: authorization } },
    }) as unknown as Db,
  env: readEnv,
  fetch: safeFetch() as typeof fetch,
  now: () => Date.now(),
};

/** What the other server answered: its word, and for what it took an answer. */
export type Reply = { outcome: string; answer?: Row };

/** The words of the other server that a person can act on, each with the app's code for it. */
const CODES: Record<string, string> = {
  server_not_allowed: "DKR06",
  unauthorized: "DKR07",
  invitation_used: "DKR07",
  invitation_expired: "DKR07",
  environment_differs: "DKR09",
  same_business: "DKR10",
  party_linked: "DKR11",
  other_business: "DKR15",
  no_answer: "DKR08",
  moved: "DKR08",
};
/** The other server refused with a word a person can do nothing about here. */
const REFUSED_THERE = "DKR16";

/** Sends one signed message. Whatever goes wrong on the way is "no_answer": the same message is sent again. */
export async function send(message: Row, fetcher: typeof fetch): Promise<Reply> {
  const signal = AbortSignal.timeout(SEND_TIMEOUT_MS);
  try {
    const res = await fetcher(String(message.url), {
      method: "POST",
      headers: { ...(message.headers as Record<string, string>), "Content-Type": "application/json" },
      body: String(message.body),
      signal,
    });
    const raw = await readBoundedBytes(res, MAX_ANSWER_BYTES, signal);
    const said = raw && JSON.parse(new TextDecoder().decode(raw));
    // the one word that counts with a 5xx: the message waits as with any other, and the database keeps where the business is now
    const later = res.status >= 500 && said?.outcome !== "moved";
    if (typeof said?.outcome !== "string" || later) return { outcome: "no_answer" };
    const taken = said.answer !== null && typeof said.answer === "object" && !Array.isArray(said.answer);
    return taken ? { outcome: said.outcome, answer: said.answer } : { outcome: said.outcome };
  } catch (error) {
    logLine("warn", FN, "no_answer", { error: describeError(error) });
    return { outcome: "no_answer" };
  }
}

/** Takes one message that is due ([eventId]: that one only), sends it and books the answer; null when none is due. */
async function sendOne(db: Db, deps: Deps, eventId: string | null = null): Promise<{ reply: Reply; booked: Row } | null> {
  const taken = await db.rpc("business_outbox_take", { p_lease_seconds: LEASE_SECONDS, p_event_id: eventId });
  if (taken.error) throw new Error(`business_outbox_take: ${describeError(taken.error)}`);
  if (!taken.data) return null;
  const message = taken.data as Row;
  const reply = await send(message, deps.fetch);
  const settled = await db.rpc("business_outbox_settle", {
    p_event_id: message.event_id,
    p_lease_token: message.lease_token,
    p_result: reply,
  });
  if (settled.error) throw new Error(`business_outbox_settle: ${describeError(settled.error)}`);
  return { reply, booked: (settled.data ?? {}) as Row };
}

/** Sends what is due, [WORKERS] at a time, until nothing is or the run's time is spent. */
async function sendDue(deps: Deps, requestId?: string): Promise<Response> {
  const db = deps.service();
  const started = deps.now();
  const sent: Record<string, number> = {};
  let failures = 0;
  await Promise.all(Array.from({ length: WORKERS }, async () => {
    while (deps.now() - started < RUN_BUDGET_MS) {
      try {
        const one = await sendOne(db, deps);
        if (one === null) return;
        const state = String(one.booked.state);
        sent[state] = (sent[state] ?? 0) + 1;
      } catch (error) {
        // this worker stops, the others go on; the lease gives the message back
        failures++;
        logLine("error", FN, "not_sent", { error: describeError(error) }, requestId);
        return;
      }
    }
  }));
  return ok({ sent, failures }, failures === WORKERS ? 500 : 200);
}

/** The refusal a person reads for what the other server [outcome] said. */
function refused(outcome: string): Response {
  return refuse(outcome, 409, undefined, { code: CODES[outcome] ?? REFUSED_THERE });
}

/** A text of the card, no longer than one can be. */
const text = (value: unknown) => (typeof value === "string" ? value.slice(0, 300) : null);

/** Shows the business behind an invitation, as its own server describes it. */
async function open(person: Db, deps: Deps, input: Row): Promise<Response> {
  const asked = await person.rpc("remote_link_open_v1", { p_workspace_id: input.workspace_id, p_link_text: input.link });
  if (asked.error) return refuseDb(asked.error, 409);
  const question = asked.data as Row;
  const reply = await send(question, deps.fetch);
  const card = reply.answer?.card as Row | undefined;
  if (reply.outcome !== "applied") return refused(reply.outcome);
  if (!card || card.origin !== question.server) return refused("no_answer");
  return ok({
    side: text(reply.answer?.side),
    server: question.server,
    renews: question.renews ?? null,
    name: text(card.name),
    country: text(card.country),
    tax_number: text(card.tax_number),
    environment: text(card.environment),
  });
}

/** Agrees to an invitation and tells the other server at once. Without an answer the message stays on the list. */
async function accept(person: Db, deps: Deps, input: Row): Promise<Response> {
  const agreed = await person.rpc("remote_link_accept_v1", {
    p_workspace_id: input.workspace_id,
    p_link_text: input.link,
    p_side: input.side,
    p_party_id: input.party_id,
    p_request_id: input.request_id,
  });
  if (agreed.error) return refuseDb(agreed.error, 409);
  const link = agreed.data as Row;
  const one = link.event_id ? await sendOne(deps.service(), deps, String(link.event_id)) : null;
  if (one?.booked.state === "refused") return refused(String(one.booked.outcome));
  return ok({ link_id: link.link_id, state: one?.booked.link ?? link.state, delivered: one?.booked.state === "delivered" });
}

/** The job's run, or one step of a person. */
export async function handle(
  req: Request,
  deps: Deps = defaultDeps,
  began: Began = notScheduled,
): Promise<Response> {
  if (req.method === "OPTIONS") return preflight();
  if (req.method !== "POST") return refuse("method_not_allowed", 405);
  const delegated = refuseDelegated(req);
  if (delegated) return delegated;
  const authorization = req.headers.get("authorization") ?? "";
  const bearer = authorization.match(/^Bearer\s+(.+)$/i)?.[1];
  const given = req.headers.get(OUTBOX_SECRET_HEADER);
  const secret = deps.env("BUSINESS_OUTBOX_SECRET");
  const serviceKey = deps.env("SUPABASE_SERVICE_ROLE_KEY");
  if ((secret && given && sameSecret(given, secret)) || (serviceKey && bearer && sameSecret(bearer, serviceKey))) {
    return await sendDue(deps, began("deskilo-business-outbox"));
  }
  if (!bearer) return refuse("not allowed", 401);
  const raw = await readBoundedBytes(req, MAX_REQUEST_BYTES);
  let input: Row | null = null;
  try {
    input = raw && JSON.parse(new TextDecoder().decode(raw));
  } catch {
    // handled: no JSON is no request
  }
  if (input?.action === "open") return await open(deps.person(authorization), deps, input);
  if (input?.action === "accept") return await accept(deps.person(authorization), deps, input);
  return refuse("bad_request", 400);
}

/** The function as it is served: whatever [handle] throws is the envelope of an error. */
export const serve = (deps: Deps = defaultDeps) => guardJob(FN, deps.service, (req, began) => handle(req, deps, began));

if (import.meta.main) Deno.serve(serve());
