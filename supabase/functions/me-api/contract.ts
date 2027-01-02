// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a request may look like: the types of contracts/me/operations.txt, and the reading of an address and of a cursor.
// Nothing here knows an operation; the list is operations.g.ts.
import { base64url, isObject, unbase64 } from "../_shared/encoding.ts";

export type Field = {
  type?: "uuid" | "datetime" | "date" | "month" | "integer" | "boolean" | "text" | "enum" | "object";
  list?: number;
  maxLength?: number;
  min?: number;
  max?: number;
  values?: string[];
  required?: boolean;
  own_only?: boolean;
  apps_only?: boolean;
};
export type Own = {
  rpc?: string;
  /** argument of the function → where its value comes from; null: nothing is given; a trailing "?": left out when absent. */
  args?: Record<string, string | null>;
  value?: string;
  page?: { size: number; from: Record<string, string> };
  /** The body is a picture, not JSON; every field is in the address. */
  picture?: "photo" | "emblem";
};
export type Operation = {
  id: string;
  method: string;
  path: string;
  for: string[];
  input: Record<string, Field>;
  page?: boolean;
  own?: Own;
  scope?: string;
  write?: string;
  status?: number;
};
export type Args = Record<string, unknown>;
/** What a door answers: a body or the bytes of a picture, or the word and the facts of a refusal. */
export type Said = { status: number; body?: unknown; bytes?: ReadableStream<Uint8Array<ArrayBuffer>> | null; code?: string; replayed?: boolean; retry_after?: number; [more: string]: unknown };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const DATETIME = /^(?!0000)\d{4}-\d\d-\d\dT([01]\d|2[0-3]):[0-5]\d(:[0-5]\d(\.\d{1,6})?)?(Z|[+-](0\d|1[0-4]):[0-5]\d)$/;
/** What Postgres keeps in no text: a NUL, and half of a character. */
export const UNFIT = /[\0\p{Cs}]/u;
export const isUuid = (v: unknown): v is string => typeof v === "string" && UUID.test(v);
/** 30 February is none. */
const isDay = (v: string) => /^(?!0000)\d{4}-\d\d-\d\d$/.test(v) && !Number.isNaN(Date.parse(v)) && new Date(v).toISOString().startsWith(v);

/** [v] in the type its field has in the contract, or undefined. From an address everything arrives as text. */
export function typed(field: Field, v: unknown, fromAddress = false): unknown {
  if (field.list) {
    // in an address the ids stand behind each other, parted by commas
    const one = { ...field, list: 0 }, items = fromAddress && typeof v === "string" ? v.split(",") : v;
    return Array.isArray(items) && items.length <= field.list && items.every((x) => typed(one, x) !== undefined) ? items : undefined;
  }
  if (field.type === "integer") {
    const n = fromAddress && typeof v === "string" && /^-?\d{1,15}$/.test(v) ? Number(v) : v;
    return typeof n === "number" && Number.isSafeInteger(n) && n >= (field.min ?? -Infinity) && n <= (field.max ?? Infinity) ? n : undefined;
  }
  if (field.type === "boolean") {
    if (fromAddress) return v === "true" ? true : v === "false" ? false : undefined;
    return typeof v === "boolean" ? v : undefined;
  }
  if (field.type === "object") return isObject(v) ? v : undefined;
  if (typeof v !== "string") return undefined;
  const good = field.type === "uuid"
    ? UUID.test(v)
    : field.type === "datetime"
    ? DATETIME.test(v) && isDay(v.slice(0, 10))
    : field.type === "date"
    ? isDay(v)
    : field.type === "month"
    ? /^(?!0000)\d{4}-(0[1-9]|1[0-2])$/.test(v)
    : field.type === "enum"
    ? (field.values ?? []).includes(v)
    : v.length <= (field.maxLength ?? 500) && !UNFIT.test(v);
  return good ? v : undefined;
}

/** `/v1/meetings/{id}` against `/v1/meetings/7`: the named parts, or null. */
export function matched(template: string, path: string): Record<string, string> | null {
  const a = template.split("/"), b = path.split("/"), out: Record<string, string> = {};
  if (a.length !== b.length) return null;
  for (let i = 0; i < a.length; i++) {
    if (!a[i].startsWith("{")) {
      if (a[i] !== b[i]) return null;
      continue;
    }
    if (b[i] === "") return null;
    try {
      out[a[i].slice(1, -1)] = decodeURIComponent(b[i]);
    } catch {
      return null; // handled: a broken escape is an address nobody serves
    }
  }
  return out;
}

const enc = new TextEncoder(), dec = new TextDecoder("utf-8", { fatal: true });
/** [body] as an app of somebody else gets it. Where the next page starts is a small object of the function that answered; such an app
 * gets one opaque word for it, which names its list: the word of another list is refused and never read as "from the start". */
export const paged = (op: string, body: unknown): unknown =>
  isObject(body) && isObject(body.next) ? { ...body, next: base64url(enc.encode(JSON.stringify([op, body.next]))) } : body;
/** Where a list goes on, as its function wants it: DesKilo's own app gives the object back as it got it, as JSON text. */
export function cursorOf(op: Operation, sent: unknown, own: boolean): Record<string, string> | undefined {
  if (typeof sent !== "string" || sent.length > 1_000) return undefined;
  try {
    const read = JSON.parse(own ? sent : dec.decode(unbase64(sent))), c = own ? read : read[0] === op.id ? read[1] : null;
    if (!isObject(c) || !Object.values(c).every((v) => typeof v === "string" && v.length <= 400 && !UNFIT.test(v))) return undefined;
    const names = Object.values(op.own?.args ?? {}).flatMap((from) => /^cursor\.([a-z_]+)/.exec(from ?? "")?.[1] ?? []);
    return !own || Object.keys(c).length === names.length && names.every((n) => n in c) ? c as Record<string, string> : undefined;
  } catch {
    return undefined; // handled: what is no cursor is the caller's mistake, answered as such
  }
}
