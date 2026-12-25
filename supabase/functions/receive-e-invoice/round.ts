// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One business's round: the pages of its search, each document stored once.
// The order of the results is not documented, so the position moves only when
// a search has reached its end; until then its cursor and the highest time seen
// are kept after each page whose documents are all stored. A round that ends
// anywhere is read again from there, and a stored document stays as it is.

import { describeError, logLine } from "../_shared/log.ts";
import { type Config, type Fetch, toBase64 } from "../_shared/platform_client.ts";
import { embeddedInvoice } from "../_shared/embedded.ts";
import { ORIGINAL_BYTES, type Received, unreadable } from "../_shared/received_document.ts";
import { type Failure, type Flow, type Page, Platform, ReadEnded } from "./platform.ts";

export const FN = "receive-e-invoice";

/** A run lasts this long: no business is claimed, no page asked and no document fetched after it. */
export const RUN_BUDGET_MS = 60_000;
/** The pages one business is read in a round, so that the others have their turn. */
export const PAGES_A_ROUND = 5;
/** The new documents one business is given in a round, for the same reason. */
export const DOCUMENTS_A_ROUND = 100;
/** The search looks this far behind the position: a flow can show up a little after its own time. */
const OVERLAP_MS = 10 * 60 * 1000;
/** The bytes of documents one business is given in a round: the function's processor time is short, and each byte is
 * read, searched and encoded. What does not fit waits for the next round. The pages have bounds of their own. */
export const BYTES_A_ROUND = 40 * 1024 * 1024;
/** In how many rounds the platform may fail to hand one document over before the business goes on without it. A lone
 * document is then asked for during more than a day. The schedule comes every hour; after a failed round the business
 * waits 5, 10, 20, 40, 80, 160, 320 and then 360 minutes (einvoice_receive_finish_v1). So the rounds fall on the hours
 * 0, 1, 2, 3, 4, 6, 9, 15, 21 and 27 at the earliest: the ninth is still within the day, the tenth is not. */
export const ROUNDS_UNTIL_GIVEN_UP = 10;
/** So many failing documents, while nothing else is handed over, are taken for faults of their own. With more, the
 * platform itself is failing, and no document may be given up for that. */
const FAILING_ALONE = 3;

type Row = Record<string, unknown>;
/** A flow whose document was not handed over this time, why, and what did come of it. */
type Failed = { flow: Flow; failure: Failure; came: Received | null };

export type Db = {
  rpc: (fn: string, args: Row) => PromiseLike<{ data: unknown; error: unknown }>;
};

/** What the claim hands out: the business, its lease, its account, and where its read goes on. */
export type Claim = {
  workspace_id: string;
  lease_token: string;
  config: Config;
  read_position: string | null;
  search_cursor: string | null;
  undelivered: Record<string, number>;
  server_now: string;
};

/** What a round did, as the database keeps it. */
export type Result = {
  pages: number;
  stored: number;
  known: number;
  unreadable: number;
  skipped: number;
  complete: boolean;
  undelivered: Record<string, number>;
  failure: Failure | null;
};

/** An error's kind for a log line: the code the database gave, or the error's class. Its message can quote a value. */
export function errorKind(error: unknown): string {
  const type = describeError(error).type;
  return /^[A-Za-z0-9_]{1,40}$/.test(type) ? type : "unknown";
}

/** Asks the database; a refusal ends the round, logged by its code alone. */
async function ask(db: Db, fn: string, args: Row): Promise<unknown> {
  const { data, error } = await db.rpc(fn, args);
  if (error) {
    logLine("error", FN, "database_refused", { call: fn, kind: errorKind(error) });
    throw new ReadEnded({ kind: "record_failed" });
  }
  return data;
}

/** One round of one business. */
export class Round {
  readonly result: Result;
  #db: Db;
  #claim: Claim;
  #platform: Platform;
  #spent: () => boolean;
  #fetched = 0;
  #handedOver = 0;

  constructor(db: Db, claim: Claim, fetchImpl: Fetch, spent: () => boolean) {
    this.#db = db;
    this.#claim = claim;
    this.#platform = new Platform(claim.config, fetchImpl);
    this.#spent = spent;
    this.result = {
      pages: 0,
      stored: 0,
      known: 0,
      unreadable: 0,
      skipped: 0,
      complete: false,
      undelivered: { ...claim.undelivered },
      failure: null,
    };
  }

  /** Reads until the search ends, a bound is met or the platform fails; never throws. */
  async read(): Promise<Result> {
    try {
      await this.#platform.connect();
      await this.#pages();
    } catch (error) {
      if (!(error instanceof ReadEnded)) logLine("error", FN, "round_failed", { kind: errorKind(error) });
      this.result.failure = error instanceof ReadEnded ? error.failure : { kind: "record_failed" };
    }
    return this.result;
  }

  async #pages(): Promise<void> {
    const { read_position, server_now } = this.#claim;
    const after = read_position === null ? null : new Date(Date.parse(read_position) - OVERLAP_MS).toISOString();
    let cursor = this.#claim.search_cursor;
    let restarted = false;
    const asked = new Set<string>();
    while (this.result.pages < PAGES_A_ROUND && !this.#spent()) {
      if (cursor !== null) asked.add(cursor);
      const page = await this.#platform.search(after, cursor, Date.parse(server_now));
      if (page === null) {
        await this.#step("restart", null, null);
        if (restarted) throw new ReadEnded({ kind: "unreachable", status: 400 });
        restarted = true;
        cursor = null;
        continue;
      }
      this.result.pages++;
      this.result.skipped += page.skipped;
      if (!await this.#storeAll(page)) return;
      const times = page.flows.map((f) => f.updatedAt).filter((t) => t !== null).sort();
      const highest = times.at(-1) ?? null;
      if (page.next === null) {
        await this.#step("end", null, highest);
        this.result.undelivered = {};
        this.result.complete = true;
        return;
      }
      // a cursor that leads back, or is none, never reaches an end: the next round searches from the position again
      if (page.next === undefined || asked.has(page.next)) {
        await this.#step("restart", null, null);
        throw new ReadEnded({ kind: "unreachable" });
      }
      await this.#step("next", page.next, highest);
      cursor = page.next;
    }
  }

  /** Stores what is new on [page]; false when a bound left some of it for the next round. */
  async #storeAll(page: Page): Promise<boolean> {
    const known = new Set(
      await ask(this.#db, "einvoice_receive_known_v1", {
        p_workspace_id: this.#claim.workspace_id,
        p_lease_token: this.#claim.lease_token,
        p_flow_ids: page.flows.map((f) => f.id),
      }) as string[],
    );
    this.result.known += known.size;
    const failures = (f: Flow) => this.result.undelivered[f.id] ?? 0;
    // those that failed before come last: they cannot use up the round of the others
    const wanted = page.flows.filter((f) => !known.has(f.id)).sort((a, b) => failures(a) - failures(b));
    const failed: Failed[] = [];
    let whole = true;
    for (const flow of wanted) {
      const got = this.#fetched < DOCUMENTS_A_ROUND && this.#hasRoom() ? await this.#document(flow) : null;
      if (got === null) {
        whole = false;
        break;
      }
      if ("failed" in got) failed.push({ flow, failure: got.failed, came: got.came });
      else await this.#store(flow, got);
    }
    await this.#countFailed(failed, whole);
    return whole;
  }

  /** Whether one more file still fits into the round, by its bytes and its time. */
  #hasRoom(): boolean {
    return this.#platform.documentBytes + ORIGINAL_BYTES <= BYTES_A_ROUND && !this.#spent();
  }

  /** The document of [flow] as it is stored, why it was not handed over this time, or null when the round has no room to
   * settle it. The data of a PDF is what is attached to it; where nothing is, the platform is asked once for the XML it
   * may have made of it. Reading a file can stop the whole function (its memory, its processor time), and then nobody is
   * left to count that: so the database counts the reading before it begins, and storing the document clears the count.
   * A file that was begun as often as others are asked for is stored without being read. */
  async #document(flow: Flow): Promise<Received | { failed: Failure; came: Received | null } | null> {
    this.#fetched++;
    const original = await this.#platform.original(flow.id);
    if ("failed" in original) return { ...original, came: null };
    this.#handedOver++;
    if (original.type !== "pdf" || original.bytes === null) return original;
    if ((this.result.undelivered[flow.id] ?? 0) >= ROUNDS_UNTIL_GIVEN_UP) return { ...original, reason: "not_processed" };
    const counted = await ask(this.#db, "einvoice_receive_opening_v1", {
      p_workspace_id: this.#claim.workspace_id,
      p_lease_token: this.#claim.lease_token,
      p_flow_id: flow.id,
    });
    if (counted !== true) throw new ReadEnded({ kind: "record_failed" });
    const attached = await embeddedInvoice(original.bytes, this.#spent);
    // cut off by the round's time: no answer about the document, whose count the round's end sets back
    if (attached === undefined) return null;
    if (attached !== null) return { ...original, xml: attached };
    if (!this.#hasRoom()) return null;
    const withoutData: Received = { ...original, reason: "no_data" };
    const converted = await this.#platform.converted(flow.id);
    if (converted === null) return withoutData;
    return typeof converted === "string" ? { ...original, xml: converted } : { ...converted, came: withoutData };
  }

  /** Counts the documents that were not handed over, gives up those that failed often enough, and ends the read while
   * one of them is still wanted: its page is not done. */
  async #countFailed(failed: Failed[], whole: boolean): Promise<void> {
    const theirOwn = this.#handedOver > 0 || (whole && failed.length <= FAILING_ALONE);
    let wanted: Failure | null = null;
    for (const { flow, failure, came } of failed) {
      const rounds = (this.result.undelivered[flow.id] ?? 0) + (theirOwn ? 1 : 0);
      if (rounds >= ROUNDS_UNTIL_GIVEN_UP) {
        await this.#store(flow, came ?? unreadable("not_delivered"));
        continue;
      }
      if (rounds > 0) this.result.undelivered[flow.id] = rounds;
      wanted = failure;
    }
    if (wanted !== null) throw new ReadEnded(wanted);
  }

  /** Stores one document as [got]; a lost lease ends the round, as nothing was written. */
  async #store(flow: Flow, got: Received): Promise<void> {
    const answer = await ask(this.#db, "einvoice_receive_store_v1", {
      p_workspace_id: this.#claim.workspace_id,
      p_lease_token: this.#claim.lease_token,
      p_flow_id: flow.id,
      p_file_name: flow.fileName,
      p_file_type: got.type,
      p_content: got.bytes === null ? null : toBase64(got.bytes),
      p_source_xml: got.xml,
      p_reason: got.reason,
      p_flow_updated_at: flow.updatedAt,
    });
    if (answer === "lease_lost") throw new ReadEnded({ kind: "record_failed" });
    delete this.result.undelivered[flow.id];
    if (answer === "known") {
      this.result.known++;
      return;
    }
    this.result.stored++;
    if (got.reason !== null) this.result.unreadable++;
  }

  /** Tells the database that a page is done, the search ended, or starts again. */
  async #step(step: "next" | "end" | "restart", cursor: string | null, highest: string | null): Promise<void> {
    const kept = await ask(this.#db, "einvoice_receive_page_v1", {
      p_workspace_id: this.#claim.workspace_id,
      p_lease_token: this.#claim.lease_token,
      p_step: step,
      p_cursor: cursor,
      p_highest: highest,
    });
    if (kept !== true) throw new ReadEnded({ kind: "record_failed" });
  }
}
