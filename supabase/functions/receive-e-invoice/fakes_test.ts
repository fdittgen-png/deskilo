// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the tests of the receiving stand on: a fake platform, whose answers are
// built from the published description of the Flow Service 1.3.0, and a fake
// database that keeps the rules of the real one (its pgTAP file proves those).
import { assertEquals } from "jsr:@std/assert@1";

export const CLIENT_SECRET = "client-secret-for-tests";
export const TOKEN = "platform-token-for-tests";
export const WORDS = "words of the platform";
export const FILE = "facture-confidentielle";
export const CONTENT = "contenu-confidentiel";

export type Row = Record<string, unknown>;

type State = {
  account: string;
  position: string | null;
  cursor: string | null;
  highest: string | null;
  undelivered: Record<string, number>;
  lease: string | null;
  run: string | null;
  failure: Row | null;
};

/** The wait after a failed round, in minutes: what einvoice_receive_finish_v1 sets, [failures] being those before it. */
export const retryMinutes = (failures: number) => Math.min(6 * 60, 5 * 2 ** failures);

/** The database: one state per business, the deliveries by business, account and flow. */
export function database(businesses: Record<string, Row>, now = "2026-12-20T00:00:00.000Z") {
  const states: Record<string, State> = {};
  const deliveries = new Map<string, Row>();
  const broken = new Set<string>(); // functions that fail when called
  const deadly = new Set<string>(); // flows whose PDF stops the function while it is read
  let stopped = () => {};
  const opened: string[] = [];
  let leases = 0;
  const max = (...times: Array<string | null>) => times.filter((t): t is string => t !== null).sort().at(-1) ?? null;
  const answer = (data: unknown) => Promise.resolve({ data, error: null as unknown });
  const key = (ws: string, flowId: unknown) => [ws, states[ws]?.account, flowId].join("\n");
  const rpc = (fn: string, args: Row) => {
    if (broken.has(fn)) {
      return Promise.resolve({ data: null as unknown, error: { code: "57014", message: `${FILE} ${WORDS}` } as unknown });
    }
    const ws = String(args.p_workspace_id);
    const held = !!states[ws]?.lease && states[ws].lease === args.p_lease_token;
    switch (fn) {
      case "einvoice_receive_claim_v1": {
        const id = Object.keys(businesses).find((b) => !states[b]?.lease && states[b]?.run !== args.p_run);
        if (!id) return answer([]);
        const account = `${businesses[id].base_url}|${businesses[id].client_id}`;
        const old = states[id]?.account === account ? states[id] : null;
        const s: State = states[id] = {
          account,
          position: old?.position ?? null,
          cursor: old?.cursor ?? null,
          highest: old?.highest ?? null,
          undelivered: old?.undelivered ?? {},
          lease: `lease-${++leases}`,
          run: String(args.p_run),
          failure: null,
        };
        return answer([{
          workspace_id: id,
          lease_token: s.lease,
          config: businesses[id],
          read_position: s.position,
          search_cursor: s.cursor,
          undelivered: { ...s.undelivered },
          server_now: now,
        }]);
      }
      case "einvoice_receive_known_v1":
        return answer(held ? (args.p_flow_ids as string[]).filter((f) => deliveries.has(key(ws, f))) : []);
      case "einvoice_receive_store_v1": {
        if (!held) return answer("lease_lost");
        delete states[ws].undelivered[String(args.p_flow_id)];
        if (deliveries.has(key(ws, args.p_flow_id))) return answer("known");
        deliveries.set(key(ws, args.p_flow_id), args);
        return answer("stored");
      }
      case "einvoice_receive_opening_v1": {
        if (!held) return answer(false);
        const id = String(args.p_flow_id);
        states[ws].undelivered = { ...states[ws].undelivered, [id]: (states[ws].undelivered[id] ?? 0) + 1 };
        opened.push(id);
        if (!deadly.has(id)) return answer(true);
        stopped();
        return new Promise<never>(() => {});
      }
      case "einvoice_receive_page_v1": {
        if (!held) return answer(false);
        const s = states[ws];
        const seen = max(s.highest, args.p_highest as string | null);
        if (args.p_step === "end") s.position = max(s.position, seen);
        s.highest = args.p_step === "next" ? seen : null;
        s.cursor = args.p_cursor as string | null;
        return answer(true);
      }
      case "einvoice_receive_finish_v1": {
        if (!held) return answer(false);
        const r = args.p_result as Row;
        Object.assign(states[ws], { lease: null, undelivered: r.undelivered ?? {}, failure: r.failure ?? null });
        return answer(true);
      }
    }
    throw new Error(`unexpected rpc ${fn}`);
  };
  return {
    states,
    deliveries,
    broken,
    deadly,
    opened,
    /** Settles when the function is stopped in the middle of a run: nothing of that run is written after it. */
    stopped: () => new Promise<void>((done) => stopped = done),
    rpc,
    businesses,
    /** The flows of a business that stand in the table, sorted. */
    flows: (ws = "ws1") => [...deliveries.keys()].map((k) => k.split("\n")).filter((k) => k[0] === ws).map((k) => k[2]).sort(),
    /** The stored document of one flow of the account read last. */
    of: (flow: string, ws = "ws1") => deliveries.get(key(ws, flow))!,
  };
}

/** A complete connection to the platform at [host]. */
export const account = (id: string, host = "platform.example.test") => ({
  base_url: `https://${host}/flow`,
  token_url: `https://${host}/token`,
  client_id: id,
  client_secret: CLIENT_SECRET,
});

const day = (n: number) => `2026-12-${String(n).padStart(2, "0")}T08:00:00`;
/** Day [n] of December as the position is kept. */
export const time = (n: number) => `${day(n)}.000Z`;

/** A flow as the search answers it, changed on day [n] of December. */
export const flow = (id: unknown, n: number, more: Row = {}): Row => ({
  flowId: id,
  name: `${FILE}-${id}.xml`,
  flowSyntax: "CII",
  flowProfile: "CIUS",
  processingRule: "B2B",
  processingRuleSource: "Computed",
  flowDirection: "In",
  flowType: "SupplierInvoice",
  submittedAt: `${day(n)}Z`,
  updatedAt: `${day(n)}Z`,
  acknowledgement: { status: "Ok" },
  ...more,
});

export type Page = { results: unknown; nextCursor?: unknown } | number;

/** The platform: its pages by cursor ("" the first), its documents by flow id
 * (a status, a text or an answer; an XML invoice when none is named), and by
 * the id after "converted " what it made of one (404 when none is named). */
export function platform(
  pages: Record<string, Page>,
  documents: Record<string, number | string | (() => Response)> = {},
  token = 200,
) {
  const searches: Row[] = [];
  const fetched: string[] = [];
  const converted: string[] = [];
  const refusal = (status: number) => new Response(JSON.stringify({ errorCode: "E", errorMessage: WORDS }), { status });
  const answer = (url: URL, init?: RequestInit): Response => {
    if (url.pathname === "/token") {
      return token === 200 ? Response.json({ access_token: TOKEN, token_type: "Bearer" }) : refusal(token);
    }
    assertEquals(new Headers(init?.headers).get("authorization"), `Bearer ${TOKEN}`);
    if (url.pathname === "/flow/v1/flows/search") {
      const body = JSON.parse(String(init?.body)) as Row;
      searches.push(body);
      const page = pages[String(body.cursor ?? "")] ?? 400;
      return typeof page === "number" ? refusal(page) : Response.json({ limit: 100, ...page });
    }
    const docType = url.searchParams.get("docType");
    assertEquals(["Original", "Converted"].includes(String(docType)), true);
    const id = decodeURIComponent(url.pathname.replace("/flow/v1/flows/", ""));
    (docType === "Original" ? fetched : converted).push(id);
    const doc = docType === "Converted" ? documents[`converted ${id}`] ?? 404 : documents[id] ?? `<?xml version="1.0"?><Invoice>${CONTENT} ${id}</Invoice>`;
    return typeof doc === "number" ? refusal(doc) : typeof doc === "string" ? new Response(doc) : doc();
  };
  const fetchFn = ((input: string | URL | Request, init?: RequestInit) => {
    try {
      return Promise.resolve(answer(new URL(String(input)), init));
    } catch (error) {
      return Promise.reject(error);
    }
  }) as typeof fetch;
  return { fetchFn, searches, fetched, converted };
}
