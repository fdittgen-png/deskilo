// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M2 -- the person's calendar address, as an iCalendar feed (RFC 5545) that Outlook, Apple Calendar and any other
// client subscribes to. The address is the person's: `GET <function>/<address>.ics`. The database says what it shows
// (me_calendar_feed_read_v1, callable by the service role in this function only): the busy times by default, each called
// by the person's word; the full dates when the person chose them. An address that does not answer, any other path and
// any other method are one same "not found". The answer never repeats the address.
import { refuseDelegated } from "../_shared/delegated.ts";

/** What the database answers for an address: null when it does not answer. */
export type FeedItem = {
  uid: string;
  start: string;
  end?: string | null;
  day?: string | null;
  /** Whether the date is a day without an hour. */
  all_day?: boolean | null;
  title?: string | null;
  business?: string | null;
  /** Where in the business or outside it the date takes place, when it says so. */
  place?: string | null;
};
export type Feed = { detail: string; items: FeedItem[] };

export type Deps = {
  read: (address: string) => Promise<Feed | null>;
  now: () => Date;
};

const ADDRESS = /^[0-9a-f]{64}$/;

/** The one answer for every address that does not answer, every other path and every other method. */
function notFound(): Response {
  return new Response("not found", { status: 404, headers: { "Content-Type": "text/plain; charset=utf-8" } });
}

/** The address of a request: the last path segment, without its `.ics`, or null. */
export function addressOf(url: string): string | null {
  const last = new URL(url).pathname.split("/").filter((s) => s !== "").pop() ?? "";
  const address = last.endsWith(".ics") ? last.slice(0, -4) : last;
  return ADDRESS.test(address) ? address : null;
}

export async function handle(req: Request, deps: Deps): Promise<Response> {
  const delegated = refuseDelegated(req);
  if (delegated !== null) return delegated;
  if (req.method !== "GET" && req.method !== "HEAD") return notFound();
  const address = addressOf(req.url);
  if (address === null) return notFound();
  const feed = await deps.read(address);
  if (feed === null) return notFound();
  const body = calendarText(feed.items, deps.now());
  return new Response(req.method === "HEAD" ? null : body, {
    status: 200,
    headers: {
      "Content-Type": "text/calendar; charset=utf-8",
      "Content-Disposition": 'inline; filename="calendar.ics"',
      "Cache-Control": "private, max-age=900",
      "Referrer-Policy": "no-referrer",
      "X-Content-Type-Options": "nosniff",
    },
  });
}

// ── RFC 5545: the same rules as the app's calendar file (lib/features/reservations/domain/reservation_calendar_file.dart)

/** `20260329T003000Z` */
export function instant(value: string): string {
  return new Date(value).toISOString().replace(/[-:]/g, "").replace(/\.\d{3}/, "");
}

/** `20260329` for `2026-03-29`, and the day after it. */
function day(value: string, plus = 0): string {
  const d = new Date(`${value}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + plus);
  return d.toISOString().slice(0, 10).replace(/-/g, "");
}

/** TEXT escaping (§3.3.11): backslash, semicolon, comma, line breaks; other control characters dropped. */
export function escapeText(value: string): string {
  let out = "";
  for (const ch of value.replace(/\r\n?/g, "\n")) {
    const c = ch.codePointAt(0)!;
    if (ch === "\\") out += "\\\\";
    else if (ch === ";") out += "\\;";
    else if (ch === ",") out += "\\,";
    else if (ch === "\n") out += "\\n";
    else if (c < 0x20 || c === 0x7f) continue;
    else out += ch;
  }
  return out;
}

/** Folds a content line at 75 octets, never inside a UTF-8 sequence (§3.1). */
export function fold(line: string): string[] {
  const bytes = new TextEncoder().encode(line);
  if (bytes.length <= 75) return [line];
  const pieces: string[] = [];
  let start = 0;
  let first = true;
  while (start < bytes.length) {
    let end = Math.min(start + (first ? 75 : 74), bytes.length);
    if (end < bytes.length) {
      while (end > start && (bytes[end] & 0xc0) === 0x80) end--;
    }
    const piece = new TextDecoder().decode(bytes.subarray(start, end));
    pieces.push(first ? piece : " " + piece);
    first = false;
    start = end;
  }
  return pieces;
}

/** The feed: one VCALENDAR, a VEVENT per date; a day without an hour, and a date without an end, is a whole day. */
export function calendarText(items: FeedItem[], now: Date): string {
  const lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//DesKilo//Calendar//EN", "CALSCALE:GREGORIAN"];
  const stamp = instant(now.toISOString());
  for (const item of items) {
    lines.push("BEGIN:VEVENT", `UID:${item.uid}`, `DTSTAMP:${stamp}`);
    const timed = item.end && !item.all_day;
    if (timed) {
      lines.push(`DTSTART:${instant(item.start)}`, `DTEND:${instant(item.end!)}`);
    } else if (item.day) {
      lines.push(`DTSTART;VALUE=DATE:${day(item.day)}`, `DTEND;VALUE=DATE:${day(item.day, 1)}`);
    } else {
      lines.push(`DTSTART:${instant(item.start)}`, `DTEND:${instant(item.start)}`);
    }
    lines.push(`SUMMARY:${escapeText(item.title ?? "")}`);
    const where = [item.place, item.business].filter((w) => w).join(", ");
    if (where) lines.push(`LOCATION:${escapeText(where)}`);
    lines.push(timed ? "TRANSP:OPAQUE" : "TRANSP:TRANSPARENT", "END:VEVENT");
  }
  lines.push("END:VCALENDAR");
  return lines.flatMap(fold).map((l) => l + "\r\n").join("");
}
