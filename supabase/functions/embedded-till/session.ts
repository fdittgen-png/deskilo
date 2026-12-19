// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4457 (E06) -- a till board's session commands: what the board reads before it acts, the session opened with its
// float, a cash entry, the expected cash, the count and close, and the day close and its summary. Each goes to a board
// function that takes the lease's till (migration 1206), never one the board sends; handler.ts adds the till and passes
// each value under its own name.

import { asI64, ExactDecimal, type ExactValue } from "../_shared/exact_json.ts";

export const SESSION_COMMANDS: Record<string, { fn: string; args: readonly string[] }> = {
  session: { fn: "counter_board_session_v1", args: [] },
  session_open: { fn: "counter_board_session_open_v1", args: ["request_id", "float_minor", "denominations"] },
  cash_entry: { fn: "counter_board_cash_entry_v1", args: ["request_id", "session_id", "kind", "amount_minor", "reason"] },
  session_expected: { fn: "counter_board_session_expected_v1", args: ["session_id"] },
  session_close: {
    fn: "counter_board_session_close_v1",
    args: ["request_id", "session_id", "counted_minor", "denominations", "difference_reason"],
  },
  day_close: { fn: "counter_board_day_close_v1", args: ["request_id", "business_date"] },
  day_report: { fn: "counter_board_day_report_v1", args: ["day_close_id"] },
};

/** The session commands that move cash or close: a lost answer, or a request id held elsewhere, is uncertain. */
export const SESSION_WRITES: ReadonlySet<string> = new Set(["session_open", "cash_entry", "session_close", "day_close"]);

/** A reason's code, as the business's list holds it (counter_cash_reasons.code). */
const REASON = /^[a-z0-9_]{1,40}$/;
const DAY = /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/;
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
/** The most values a till's drawer carries (counter_tills.denominations) and the most of one a count names. */
const MAX_DENOMINATIONS = 40; // not-mirrored: counter_tills.denominations' cardinality check (0997)
const MAX_PIECES = 999999n; // not-mirrored: counter_denominations_total's six-digit count of one value (0907)

/** A count by denomination: each value of one note or coin in minor units, and how many of it. */
function denominationsOk(v: ExactValue | undefined): boolean {
  if (v === null || v === undefined) return true;
  if (typeof v !== "object" || Array.isArray(v) || v instanceof ExactDecimal) return false;
  const entries = Object.entries(v as Record<string, ExactValue>);
  return entries.length <= MAX_DENOMINATIONS &&
    entries.every(([k, n]) => /^[1-9][0-9]{0,8}$/.test(k) && asI64(n) !== null && (n as bigint) >= 0n && (n as bigint) <= MAX_PIECES);
}

const amount = (v: ExactValue | undefined, min: bigint) => v !== undefined && asI64(v) !== null && (v as bigint) >= min;

/** Whether [v] is a value of the session argument [key] (true for a key that is not one of a session's). */
export function sessionArgOk(key: string, v: ExactValue | undefined): boolean {
  switch (key) {
    case "session_id":
    case "day_close_id":
      return typeof v === "string" && UUID.test(v);
    case "float_minor":
    case "counted_minor":
      return amount(v, 0n);
    case "amount_minor":
      return amount(v, 1n);
    case "kind":
      return v === "paid_in" || v === "paid_out";
    case "reason":
      return typeof v === "string" && REASON.test(v);
    case "difference_reason":
      return v === null || v === undefined || (typeof v === "string" && REASON.test(v));
    case "denominations":
      return denominationsOk(v);
    case "business_date":
      return typeof v === "string" && DAY.test(v);
    default:
      return true;
  }
}
