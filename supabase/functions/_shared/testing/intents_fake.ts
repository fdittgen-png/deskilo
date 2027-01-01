// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3917 -- an in-memory stand-in for the service client the payment webhooks
// use: payment_intents rows the queries really filter (eq, in, like
// 'prefix%') and update, the stored credentials, and every rpc recorded with
// its arguments, so a test sees which order id was written and settled.
// `afterRead` runs once after read number `afterReadAt` (1 by default) of
// payment_intents: the place a test puts the order request's own late write.
// `readError` makes every read of payment_intents fail.
// It keeps refunds and disputes as the database does (payment_adjustment_put_v1,
// mark_payment_reversed): one record per number, a final state never opened
// again, the payment reversed while one of them holds money. `kept()` names them.

type Row = Record<string, unknown>;

export type IntentsFake = {
  rows: Row[];
  rpcCalls: Array<{ name: string; args: Row }>;
  reads: number;
  /** The businesses and providers whose messages are marked as not readable, once each, as "workspace provider". */
  unread: string[];
  /** Every record kept, as "kind number state amount currency". */
  kept: () => string[];
  // deno-lint-ignore no-explicit-any
  admin: any;
};

export function intentsFake(opts: {
  /** The businesses (true: every one) that stand on a chosen date and hold a live key. */
  chosenDate?: boolean | string[];
  rows: Row[];
  credentials: Row;
  /** What a read of every business's credentials answers: workspace_id, config. */
  businesses?: Row[];
  afterRead?: (rows: Row[]) => void;
  afterReadAt?: number;
  readError?: boolean;
  rpcErrors?: Record<string, string>;
}): IntentsFake {
  const records = new Map<string, { row: Row; state: string; money: string }>();
  /** Sets the payment [row] to what its records say, and answers its status. */
  const follow = (row: Row) => {
    const held = [...records.values()].some((r) => r.row === row && !["failed", "won"].includes(r.state));
    if (held && row.status === "captured") row.status = "reversed";
    if (!held && row.status === "reversed") row.status = "captured";
    return row.status;
  };
  /** What the database's own functions do to the rows. */
  const written = (name: string, args: Row): unknown => {
    const row = fake.rows.find((r) => name === "payment_adjustment_put_v1" ? r.id === args.p_intent_id : r.order_id === args.p_order_id);
    if (!row) return null;
    if (name === "settle_online_payment") {
      if (row.status === "created") row.status = "captured";
      return follow(row) && null;
    }
    if (name === "mark_payment_reversed") {
      const kind = /dispute|chargeback/i.test(String(args.p_reason)) ? "dispute" : "refund";
      const known = [...records].some(([key, r]) => r.row === row && key.startsWith(kind) && !["failed", "won"].includes(r.state));
      if (!known) records.set(`${kind} -`, { row, state: kind === "dispute" ? "open" : "done", money: "?" });
      return follow(row);
    }
    if (name !== "payment_adjustment_put_v1") return null;
    const key = `${args.p_kind} ${args.p_number}`;
    const state = args.p_state === "open" ? records.get(key)?.state ?? "open" : String(args.p_state);
    if (args.p_whole_list_no_other_holds || (args.p_kind !== "fee" && !["failed", "won"].includes(state))) records.delete(`${args.p_kind} -`);
    // a fee holds nothing, so it stands on no payment here
    records.set(key, { row: args.p_kind === "fee" ? {} : row, state, money: `${args.p_amount_cents} ${args.p_currency}` });
    return follow(row);
  };
  const rests = (id: unknown) => Array.isArray(opts.chosenDate) ? opts.chosenDate.includes(String(id)) : opts.chosenDate === true;
  const fake: IntentsFake = {
    rows: opts.rows,
    rpcCalls: [],
    reads: 0,
    unread: [],
    kept: () => [...records].map(([key, r]) => `${key} ${r.state} ${r.money}`),
    admin: null,
  };
  let lateWriteDone = false;
  fake.admin = {
    from(table: string) {
      const filters: Array<(r: Row) => boolean> = [];
      let update: Row | null = null;
      let selected = false;
      const matching = () =>
        fake.rows.filter((r) => filters.every((f) => f(r)));
      const run = () => {
        if (table === "payment_credentials") {
          return { data: { config: opts.credentials }, error: null };
        }
        if (update) {
          const hit = matching();
          for (const r of hit) Object.assign(r, update);
          return {
            data: selected ? hit.map((r) => ({ ...r })) : null,
            error: null,
          };
        }
        fake.reads++;
        if (opts.readError) {
          return { data: null, error: { message: "read failed" } };
        }
        const hit = matching();
        if (
          fake.reads === (opts.afterReadAt ?? 1) && opts.afterRead &&
          !lateWriteDone
        ) {
          lateWriteDone = true;
          opts.afterRead(fake.rows);
        }
        return { data: hit.length ? { ...hit[0] } : null, error: null };
      };
      const chain = {
        select: () => {
          if (update) selected = true;
          return chain;
        },
        update: (values: Row) => {
          update = values;
          return chain;
        },
        eq: (c: string, v: unknown) => {
          filters.push((r) => r[c] === v);
          return chain;
        },
        in: (c: string, v: unknown[]) => {
          filters.push((r) => v.includes(r[c]));
          return chain;
        },
        like: (c: string, pattern: string) => {
          const prefix = pattern.replace(/%$/, "");
          filters.push((r) => String(r[c] ?? "").startsWith(prefix));
          return chain;
        },
        maybeSingle: () => Promise.resolve(run()),
        then: (
          resolve: (v: unknown) => unknown,
          reject?: (e: unknown) => unknown,
        ) =>
          Promise.resolve(
            table === "payment_credentials"
              ? { data: opts.businesses ?? [{ workspace_id: "ws-1", config: opts.credentials }], error: null }
              : run(),
          ).then(resolve, reject),
      };
      return chain;
    },
    rpc(name: string, args: Row) {
      // asked before every booking: the business is still here
      if (name === "payment_late_note_v1") return Promise.resolve({ data: false, error: null });
      // asked before every use of a provider's key: refused while the business stands on a chosen date
      if (name === "refuse_payment_provider_v1") return Promise.resolve({ data: null, error: rests(args.p_workspace_id) ? { code: "DKT05" } : null });
      if (name === "payment_messages_unread_v1") {
        const mark = `${args.p_workspace_id} ${args.p_provider}`;
        fake.unread = [...fake.unread.filter((m) => m !== mark), ...(args.p_unread ? [mark] : [])];
        return Promise.resolve({ data: true, error: null });
      }
      fake.rpcCalls.push({ name, args });
      const message = opts.rpcErrors?.[name];
      return Promise.resolve({
        data: message ? null : written(name, args),
        error: message ? { message } : null,
      });
    },
  };
  return fake;
}
