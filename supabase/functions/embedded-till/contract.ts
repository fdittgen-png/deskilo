// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4452 (E01A) -- the embedded till contract (contracts/embedded_till/v1) as the TypeScript adapter reads it: the canonical
// form and its digest, the money and quantity forms, and the protocol check. It reads documents through the exact codec
// (_shared/exact_json.ts), so an integer keeps every digit; the Dart producer and the board's C read the same fixtures.
// See docs/design/embedded-till-contract.md.
import { ExactDecimal, type ExactValue, I64_MAX, I64_MIN } from "../_shared/exact_json.ts";

/** The protocol major this adapter speaks; a document of another major is refused. */
export const PROTOCOL_MAJOR = 1;

/** The capabilities a profile may require, by their wire names. */
export const CAPABILITIES: readonly string[] = [
  "basket",
  "quantity_keypad",
  "cash",
  "next_customer",
  "category_pages",
  "till_session",
  "cash_movement",
  "drawer_command",
  "offline_cash",
];

/** A document the contract refuses: its class of answer and the stable code the fixtures name. */
export class ContractRefused extends Error {
  constructor(readonly outcome: "refused" | "uncertain" | "capacity" | "unsupported", readonly code: string) {
    super(`${outcome}:${code}`);
  }
}

/** A value the canonical form cannot carry (a null, a non-integer number), with where it is. */
export class CanonicalRefused extends Error {
  constructor(readonly where: string) {
    super(where);
  }
}

const encoder = new TextEncoder();

/** Orders by the bytes of the UTF-8 form, which is the order of code points (not of UTF-16 units). */
function byUtf8(a: string, b: string): number {
  const x = encoder.encode(a), y = encoder.encode(b);
  const n = Math.min(x.length, y.length);
  for (let i = 0; i < n; i++) if (x[i] !== y[i]) return x[i] - y[i];
  return x.length - y.length;
}

function quoted(s: string): string {
  let out = '"';
  for (const ch of s) {
    const c = ch.codePointAt(0)!;
    if (c === 0x22) out += '\\"';
    else if (c === 0x5c) out += "\\\\";
    else if (c < 0x20) out += "\\u" + c.toString(16).padStart(4, "0");
    else out += ch;
  }
  return out + '"';
}

/** The canonical text of [v]: sorted keys, no whitespace, integers in decimal, no null and no other number. */
export function canonicalJson(v: ExactValue, at = "$"): string {
  if (v === null || v instanceof ExactDecimal) throw new CanonicalRefused(at);
  if (typeof v === "boolean") return v ? "true" : "false";
  if (typeof v === "bigint") return v.toString();
  if (typeof v === "string") return quoted(v);
  if (Array.isArray(v)) return "[" + v.map((x, i) => canonicalJson(x, `${at}[${i}]`)).join(",") + "]";
  const keys = Object.keys(v).sort(byUtf8);
  return "{" + keys.map((k) => quoted(k) + ":" + canonicalJson(v[k], `${at}.${k}`)).join(",") + "}";
}

/** The lower-case hex SHA-256 of [v]'s canonical bytes. */
export async function canonicalDigest(v: ExactValue): Promise<string> {
  const hash = await crypto.subtle.digest("SHA-256", encoder.encode(canonicalJson(v)));
  return Array.from(new Uint8Array(hash), (b) => b.toString(16).padStart(2, "0")).join("");
}

const AMOUNT = /^(0|-?[1-9][0-9]{0,18})$/;
const QUANTITY = /^[0-9]{1,12}(\.[0-9]{1,6})?$/;

/** An amount in minor units written as a decimal string, within signed 64 bits; null when it is not one. */
export function amountOf(text: unknown): bigint | null {
  if (typeof text !== "string" || !AMOUNT.test(text)) return null;
  const v = BigInt(text);
  return v > I64_MAX || v < I64_MIN ? null : v;
}

/** A currency's minor-unit digits the terminal accepts: 0, 2 or 3. */
export function exponentOk(e: ExactValue | undefined): boolean {
  return e === 0n || e === 2n || e === 3n;
}

/** An exact quantity as the till writes it (12 whole digits, 6 decimals), above zero; null when it is not one. */
export function quantityOf(text: unknown): string | null {
  if (typeof text !== "string" || !QUANTITY.test(text)) return null;
  return /[1-9]/.test(text) ? text : null;
}

/** The sum of two amounts, or null when it leaves signed 64 bits: a total is checked, never wrapped. */
export function amountSum(a: bigint, b: bigint): bigint | null {
  const s = a + b;
  return s > I64_MAX || s < I64_MIN ? null : s;
}

const isInt = (v: ExactValue | undefined): v is bigint => typeof v === "bigint";
type Obj = { [key: string]: ExactValue };
const isObj = (v: ExactValue | undefined): v is Obj =>
  v !== null && v !== undefined && typeof v === "object" && !Array.isArray(v) && !(v instanceof ExactDecimal);
const listOf = (v: ExactValue | undefined): ExactValue[] => (Array.isArray(v) ? v : []);

/** The protocol major a board names at enrollment: `"v1"` (the boards of today) or `{major, minor}`; null when neither. */
export function enrollmentMajor(protocol: ExactValue | undefined): number | null {
  if (typeof protocol === "string") {
    const m = /^v([0-9]{1,3})$/.exec(protocol);
    return m ? Number(m[1]) : null;
  }
  if (isObj(protocol) && isInt(protocol.major) && isInt(protocol.minor) && protocol.major <= 999n && protocol.major >= 0n) {
    return Number(protocol.major);
  }
  return null;
}

/** What a catalogue's published layout needs of the board: the checkout's basket, cash and next customer always, its
 * category pages and quantity keypad when a cell uses them. In [CAPABILITIES]' order. */
export function requiredCapabilities(layout: ExactValue | undefined): string[] {
  const need = new Set(["basket", "cash", "next_customer"]);
  for (const page of listOf(isObj(layout) ? layout.pages : undefined)) {
    const grids = isObj(page) && isObj(page.grids) ? Object.values(page.grids) : [];
    for (const grid of grids) {
      for (const cell of listOf(isObj(grid) ? grid.cells : undefined)) {
        if (!isObj(cell)) continue;
        if (cell.kind === "category_key") need.add("category_pages");
        if (cell.kind === "keypad" || (cell.kind === "function_key" && isObj(cell.params) && cell.params.function === "quantity_times")) {
          need.add("quantity_keypad");
        }
      }
    }
  }
  return CAPABILITIES.filter((c) => need.has(c));
}

/** The profile a catalogue answer carries for the board: the protocol it is written in, what it requires, and the
 * digest of its items and layout (absent when they hold a value the canonical form cannot carry). The board sells only
 * a profile it speaks, and changes to a new digest only between customers. */
export async function catalogueProfile(catalogue: ExactValue): Promise<Obj> {
  const cat = isObj(catalogue) ? catalogue : {};
  const profile: Obj = {
    protocol: { major: BigInt(PROTOCOL_MAJOR), minor: 0n },
    capabilities_required: requiredCapabilities(cat.layout),
  };
  const content: Obj = { items: cat.items ?? [] };
  if (cat.layout !== null && cat.layout !== undefined) content.layout = cat.layout;
  try {
    profile.digest = await canonicalDigest(content);
  } catch (e) {
    if (!(e instanceof CanonicalRefused)) throw e;
  }
  return profile;
}

/** #4454 terminal_response_scope -- what a draft or finalize answer was for: the lease's workspace, the board, and the
 * request, receipt and revision the board sent (null when it sent none). The adapter writes it into the answer; the
 * board takes an answer only when its scope, receipt and currency are its own attempt's, and holds any other success
 * as uncertain. */
export function responseScope(workspaceId: string, deviceId: string, args: { [key: string]: ExactValue }): Obj {
  return {
    workspace_id: workspaceId,
    device_id: deviceId,
    request_id: args.request_id ?? null,
    receipt_id: args.receipt_id ?? null,
    expected_revision: args.expected_revision ?? null,
  };
}

/** Checks a document's protocol and required capabilities against what the terminal [implemented]. */
export function checkProtocol(doc: { [key: string]: ExactValue }, implemented: ReadonlySet<string>): void {
  const p = doc.protocol;
  if (p === null || typeof p !== "object" || Array.isArray(p) || p instanceof ExactDecimal || !isInt(p.major) || !isInt(p.minor)) {
    throw new ContractRefused("unsupported", "protocol_missing");
  }
  if (p.major !== BigInt(PROTOCOL_MAJOR)) throw new ContractRefused("unsupported", "protocol_major");
  const required = doc.capabilities_required;
  if (!Array.isArray(required)) throw new ContractRefused("unsupported", "capabilities_missing");
  for (const c of required) {
    if (typeof c !== "string" || !CAPABILITIES.includes(c)) throw new ContractRefused("unsupported", "capability_unknown");
    if (!implemented.has(c)) throw new ContractRefused("unsupported", "capability_not_implemented");
  }
}
