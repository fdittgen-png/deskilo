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
