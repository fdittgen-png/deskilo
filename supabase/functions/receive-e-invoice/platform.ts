// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The platform's side of the receiving: AFNOR XP Z12-013, Flow Service 1.3.0
// (POST /v1/flows/search, GET /v1/flows/{flowId}). Every call goes through the
// checked fetch, ends after CALL_TIMEOUT_MS and is read to a bound. Nothing the
// platform sends is trusted or repeated: a failure is a fixed kind and at most
// an HTTP status.

import { readBoundedBytes } from "../_shared/body.ts";
import { clientCredentialsToken, type Config, type Fetch, join, parseJson } from "../_shared/platform_client.ts";
import { DestinationRefused } from "../_shared/safe_fetch.ts";
import { type Received, receivedDocument, unreadable } from "./document.ts";
import { invoiceXml } from "./embedded.ts";

/** The longest one call may take, its answer read to the end. */
export const CALL_TIMEOUT_MS = 15_000;
/** One file of a flow: an invoice with its attachments stays well below, and the function's memory holds it twice (as
 * bytes and as base64). The table's check holds the same number. */
export const ORIGINAL_BYTES = 10 * 1024 * 1024;
/** One page of the search: a hundred flows with their acknowledgements weigh a few hundred kilobytes. */
export const SEARCH_BYTES = 2 * 1024 * 1024;
/** A token answer is one token and its lifetime. */
const TOKEN_BYTES = 64 * 1024;
/** The most the interface gives on one page. */
const PAGE_SIZE = 100;
/** The longest cursor the state keeps. */
const CURSOR_CHARS = 2000;
/** A flow id by the published description. */
const FLOW_ID_CHARS = 64;
/** A file name by the published description. */
const FILE_NAME_CHARS = 255;
const DAY_MS = 24 * 60 * 60 * 1000;
/** No flow of this interface is older: an earlier time is a mistake. */
const EARLIEST_MS = Date.UTC(2020, 0, 1);

/** Why a business's read ended early. */
export type Failure = { kind: "refused" | "unreachable" | "address_refused" | "record_failed"; status?: number };

/** Ends the read of one business with its [failure]. */
export class ReadEnded extends Error {
  constructor(readonly failure: Failure) {
    super(failure.kind);
  }
}

/** One flow the search named: its id, its file's name made safe, and when it changed (null when no time can be read). */
export type Flow = { id: string; fileName: string; updatedAt: string | null };
/** One page: its flows, how many entries were passed over, and the next cursor: null at the end, undefined when what
 * came is no cursor. */
export type Page = { flows: Flow[]; skipped: number; next: string | null | undefined };

/** Rejects once [signal] fires: whatever a call still waits for, a name or a body, is given up. */
const ended = (signal: AbortSignal) =>
  new Promise<never>((_, reject) => signal.addEventListener("abort", () => reject(signal.reason), { once: true }));

/** The answers after which an original is not asked for again. */
const FINAL_FOR_ORIGINAL = new Set([404, 410, 413]);
/** The refusals that can pass: a right that is missing, a call that took too long or came too early. */
const TRANSIENT = new Set([403, 408, 425]);

/** A document not handed over this time, answered with [status]. */
const failedWith = (status: number): { failed: Failure } => ({ failed: { kind: "unreachable", status } });

/** One call, its answer read by [read] within the same time. A failure is told as its kind, never in its own words. */
async function call<T>(
  fetchImpl: Fetch,
  url: string,
  init: RequestInit,
  read: (res: Response, signal: AbortSignal) => Promise<T>,
): Promise<T> {
  const signal = AbortSignal.timeout(CALL_TIMEOUT_MS);
  try {
    return await Promise.race([fetchImpl(url, { ...init, signal }).then((res) => read(res, signal)), ended(signal)]);
  } catch (error) {
    if (error instanceof ReadEnded) throw error;
    throw new ReadEnded({ kind: error instanceof DestinationRefused ? "address_refused" : "unreachable" });
  }
}

/** Ends the read for a refusing [status]: a refused key waits for a person, the rest is tried again. */
const refusal = (status: number) =>
  new ReadEnded({ kind: status === 401 || status === 403 ? "refused" : "unreachable", status });

/** The platform one business is connected to. */
export class Platform {
  /** The bytes of documents read so far, those of a document that did not come whole included. */
  documentBytes = 0;
  #token = "";
  constructor(private readonly config: Config, private readonly fetchImpl: Fetch) {}

  /** Fetches the round's token. A client the endpoint refuses is answered 400 or 401 (RFC 6749, 5.2). */
  async connect(): Promise<void> {
    const bounded = ((url: string, init: RequestInit) =>
      call(this.fetchImpl, url, init, async (res, signal) => {
        const bytes = await readBoundedBytes(res, TOKEN_BYTES, signal);
        if (bytes === null) throw new ReadEnded({ kind: "unreachable" });
        return new Response(bytes, { status: res.status });
      })) as Fetch;
    const token = await clientCredentialsToken(this.config, bounded);
    if (typeof token === "string") {
      this.#token = token;
      return;
    }
    if (token.status === 400) throw new ReadEnded({ kind: "refused", status: 400 });
    throw token.ok ? new ReadEnded({ kind: "unreachable" }) : refusal(token.status);
  }

  /** The page at [cursor] of the invoices received and changed after [updatedAfter]; null when the platform does not
   * take the cursor any more. [now] is the database's clock, against which the times are judged. */
  search(updatedAfter: string | null, cursor: string | null, now: number): Promise<Page | null> {
    const where = {
      flowDirection: ["In"],
      flowType: ["SupplierInvoice"],
      ackStatus: "Ok",
      ...(updatedAfter ? { updatedAfter } : {}),
    };
    const init = {
      method: "POST",
      headers: { "Authorization": `Bearer ${this.#token}`, "Content-Type": "application/json", "Accept": "application/json" },
      body: JSON.stringify({ where, limit: PAGE_SIZE, ...(cursor ? { cursor } : {}) }),
    };
    return call(this.fetchImpl, join(this.config.base_url, "v1/flows/search"), init, async (res, signal) => {
      if (!res.ok) {
        await res.body?.cancel();
        if (res.status === 400 && cursor) return null;
        throw refusal(res.status);
      }
      const bytes = await readBoundedBytes(res, SEARCH_BYTES, signal);
      const answer = bytes === null ? {} : parseJson(new TextDecoder().decode(bytes));
      // without its list the answer is no page: taken as an empty one it would end the search and move the position
      if (!Array.isArray(answer.results)) throw new ReadEnded({ kind: "unreachable" });
      return pageOf(answer.results, answer.nextCursor, now);
    });
  }

  /** The original of [flowId], or why the platform did not hand it over this time. */
  async original(flowId: string): Promise<Received | { failed: Failure }> {
    const got = await this.#file(flowId, "Original");
    if ("failed" in got) return got;
    if ("status" in got) return FINAL_FOR_ORIGINAL.has(got.status) ? unreadable("not_available") : failedWith(got.status);
    return got.bytes === null ? unreadable("too_large") : receivedDocument(got.bytes);
  }

  /** The invoice's XML the platform made of [flowId]: null when it made none, or something else, and why when it did not
   * say this time. */
  async converted(flowId: string): Promise<string | null | { failed: Failure }> {
    const got = await this.#file(flowId, "Converted");
    if ("failed" in got) return got;
    if ("status" in got) return got.status >= 400 && got.status < 500 && !TRANSIENT.has(got.status) ? null : failedWith(got.status);
    return got.bytes === null ? null : await invoiceXml(got.bytes);
  }

  /** One file of [flowId]: its bytes (null when it is too large), the status of a refusal, or how the call failed. Only
   * a refused key (401) and a platform that is asked too often (429) end the read; whatever else goes wrong is the
   * document's own. */
  async #file(
    flowId: string,
    docType: "Original" | "Converted",
  ): Promise<{ bytes: Uint8Array<ArrayBuffer> | null } | { status: number } | { failed: Failure }> {
    const url = join(this.config.base_url, `v1/flows/${encodeURIComponent(flowId)}?docType=${docType}`);
    const init = { method: "GET", headers: { "Authorization": `Bearer ${this.#token}`, "Accept": "*/*" } };
    try {
      return await call(this.fetchImpl, url, init, async (res, signal) => {
        if (res.ok) return { bytes: await readBoundedBytes(res, ORIGINAL_BYTES, signal, (n) => this.documentBytes += n) };
        await res.body?.cancel();
        if (res.status === 401 || res.status === 429) throw refusal(res.status);
        return { status: res.status };
      });
    } catch (error) {
      // a timeout, a broken connection or a refused address: [call] told it as its kind, without a status
      if (error instanceof ReadEnded && error.failure.status === undefined) return { failed: error.failure };
      throw error;
    }
  }
}

/** The usable flows among [results], each once. */
function pageOf(results: unknown[], next: unknown, now: number): Page {
  const flows = new Map<string, Flow>();
  let skipped = 0;
  for (const entry of results) {
    const e = (entry ?? {}) as Record<string, unknown>;
    const id = flowIdOf(e.flowId);
    const ack = (e.acknowledgement as { status?: unknown } | null | undefined)?.status;
    // a flow whose checks are not over is named again once they are: that changes its time
    if (id === null || e.flowDirection !== "In" || e.flowType !== "SupplierInvoice" || (ack !== undefined && ack !== "Ok")) {
      skipped++;
      continue;
    }
    flows.set(id, { id, fileName: fileNameOf(e.name), updatedAt: timeOf(e.updatedAt, now) });
  }
  return { flows: [...flows.values()], skipped, next: cursorOf(next) };
}

/** Text the database takes and an address can carry: no control character, no half of a character. */
const isPlain = (text: string) => !/[\p{Cc}\p{Cs}]/u.test(text);

/** [value] as a flow id, or null: a dot or two would name another address. */
function flowIdOf(value: unknown): string | null {
  const usable = typeof value === "string" && value.length >= 1 && value.length <= FLOW_ID_CHARS && value !== "." &&
    value !== ".." && isPlain(value);
  return usable ? value : null;
}

/** [value] as the next cursor: null when the search ends here, undefined when it is no cursor. */
function cursorOf(value: unknown): string | null | undefined {
  if (value === undefined || value === null || value === "") return null;
  return typeof value === "string" && value.length <= CURSOR_CHARS && isPlain(value) ? value : undefined;
}

/** [value] as a time in UTC, or null: it must name its zone, and may not lie more than a day ahead of [now]. */
function timeOf(value: unknown, now: number): string | null {
  if (typeof value !== "string" || !/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?(Z|[+-]\d\d:\d\d)$/i.test(value)) return null;
  const at = Date.parse(value);
  return at >= EARLIEST_MS && at <= now + DAY_MS ? new Date(at).toISOString() : null;
}

/** [value] as a file name: its last path part, without control, invisible or direction characters, cut to length. */
function fileNameOf(value: unknown): string {
  if (typeof value !== "string") return "";
  const last = value.split(/[\\/]/).at(-1)!.replace(/\p{C}/gu, "").trim();
  return last === "." || last === ".." ? "" : [...last].slice(0, FILE_NAME_CHARS).join("");
}
