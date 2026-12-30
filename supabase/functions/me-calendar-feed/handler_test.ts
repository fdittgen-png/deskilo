// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M2 -- the calendar address's answers: the feed for an address that answers, one same "not found" for everything
// else, and a file the RFC reads.
import { assert, assertEquals } from "jsr:@std/assert@1";
import { addressOf, calendarText, type Feed, fold, handle } from "./handler.ts";

const address = "a".repeat(64);
const feed: Feed = {
  detail: "busy",
  items: [
    { uid: "1@deskilo.app", start: "2026-05-13T07:00:00Z", end: "2026-05-13T15:00:00Z", title: "Busy" },
    { uid: "2@deskilo.app", start: "2026-05-14T22:00:00Z", day: "2026-05-15", title: "Rent; May", business: "Kessler" },
  ],
};
const deps = {
  read: (a: string) => Promise.resolve(a === address ? feed : null),
  now: () => new Date("2026-05-12T10:00:00Z"),
};
const get = (path: string, method = "GET") => handle(new Request(`https://x.test/functions/v1/me-calendar-feed${path}`, { method }), deps);

Deno.test("an address that answers serves its dates as a calendar", async () => {
  const res = await get(`/${address}.ics`);
  assertEquals(res.status, 200);
  assertEquals(res.headers.get("Content-Type"), "text/calendar; charset=utf-8");
  const text = await res.text();
  assert(text.includes("DTSTART:20260513T070000Z\r\nDTEND:20260513T150000Z\r\n"));
  assert(text.includes("DTSTART;VALUE=DATE:20260515\r\nDTEND;VALUE=DATE:20260516\r\n"), "a date without an end is a day");
  assert(text.includes("SUMMARY:Rent\\; May\r\n"), "text is escaped");
  assert(!text.includes(address), "the answer never repeats the address");
});

Deno.test("a date with a place says it before its business", () => {
  const at = { start: "2026-05-13T07:00:00Z", end: "2026-05-13T08:30:00Z", title: "Site visit" };
  const text = calendarText([
    { uid: "1@deskilo.app", ...at, business: "Builders", place: "3 rue du Port" },
    { uid: "2@deskilo.app", ...at, business: "Builders", place: null },
  ], new Date("2026-05-12T10:00:00Z"));
  assert(text.includes("LOCATION:3 rue du Port\\, Builders\r\n"));
  assert(text.includes("LOCATION:Builders\r\n"));
});

Deno.test("a day without an hour is a date, whatever hour its business's midnight is", () => {
  const text = calendarText([
    { uid: "3@deskilo.app", start: "2026-10-24T22:00:00Z", day: "2026-10-25", all_day: true, title: "Fair", business: "Studio" },
    { uid: "4@deskilo.app", start: "2026-12-31T05:00:00Z", end: "2026-12-31T05:00:00Z", day: "2026-12-31", all_day: true, title: "Fair" },
    { uid: "5@deskilo.app", start: "2026-10-25T13:00:00Z", end: "2026-10-25T14:30:00Z", day: "2026-10-25", all_day: false, title: "Kick-off" },
  ], new Date("2026-05-12T10:00:00Z"));
  assert(text.includes("DTSTART;VALUE=DATE:20261025\r\nDTEND;VALUE=DATE:20261026\r\nSUMMARY:Fair\r\nLOCATION:Studio\r\nTRANSP:TRANSPARENT\r\n"));
  assert(text.includes("DTSTART;VALUE=DATE:20261231\r\nDTEND;VALUE=DATE:20270101\r\nSUMMARY:Fair\r\nTRANSP:TRANSPARENT\r\n"), "never as an hour");
  assert(text.includes("DTSTART:20261025T130000Z\r\nDTEND:20261025T143000Z\r\nSUMMARY:Kick-off\r\nTRANSP:OPAQUE\r\n"), "work at an hour keeps it");
});

Deno.test("everything else is the same not found", async () => {
  for (const [path, method] of [
    [`/${"b".repeat(64)}.ics`, "GET"],
    [`/${address.toUpperCase()}.ics`, "GET"],
    ["/", "GET"],
    ["/other", "GET"],
    [`/${address}.ics`, "POST"],
    [`/${address}.ics`, "DELETE"],
  ]) {
    const res = await get(path, method);
    assertEquals(res.status, 404, `${method} ${path}`);
    assertEquals(await res.text(), "not found");
  }
});

Deno.test("an address with or without .ics; anything else is none", () => {
  assertEquals(addressOf(`https://x.test/f/${address}`), address);
  assertEquals(addressOf(`https://x.test/f/${address}.ics`), address);
  assertEquals(addressOf(`https://x.test/f/${address}x.ics`), null);
});

Deno.test("lines fold at 75 octets, never inside a character", () => {
  const long = "SUMMARY:" + "é".repeat(60);
  const pieces = fold(long);
  for (const p of pieces) assert(new TextEncoder().encode(p).length <= 75);
  assertEquals(pieces.map((p, i) => (i === 0 ? p : p.slice(1))).join(""), long);
  const text = calendarText([], new Date("2026-05-12T10:00:00Z"));
  assert(text.startsWith("BEGIN:VCALENDAR\r\n") && text.endsWith("END:VCALENDAR\r\n"));
});
