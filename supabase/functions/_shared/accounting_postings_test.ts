// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The id each entry of the books is delivered under.
import { assertEquals } from "jsr:@std/assert@1";
import { deliveryIds, type Posting } from "./accounting_postings.ts";

/** An entry of [kind] on [date] whose one debit is [cents]. */
const entry = (kind: string, date: string, cents: number): Posting =>
  ({ kind, date, documentId: "11111111-1111-4111-8111-111111111111", lines: [{ debitCents: cents, creditCents: 0 }] }) as unknown as Posting;

Deno.test("a till session over midnight is delivered as two entries, each under its own lasting id", async () => {
  const both = [entry("till_day", "2026-01-31", 9000), entry("till_day", "2026-02-01", 9000)];
  const ids = await deliveryIds(both);
  assertEquals(new Set(ids).size, 2);
  // Asked for one day alone, the entry keeps the id it had beside the other.
  assertEquals(await deliveryIds([both[1]]), [ids[1]]);
});

Deno.test("an invoice taken back twice at the till is delivered twice", async () => {
  const ids = await deliveryIds([entry("till_payment_reversed", "2026-01-31", 5000), entry("till_payment_reversed", "2026-01-31", 5000)]);
  assertEquals(new Set(ids).size, 2);
});

Deno.test("each match of the till's money at the bank is delivered under its own id", async () => {
  const two = [
    { ...entry("till_deposit", "2026-01-31", 9000), documentId: "22222222-2222-4222-8222-222222222222" },
    { ...entry("till_deposit", "2026-01-31", 9000), documentId: "33333333-3333-4333-8333-333333333333" },
  ];
  assertEquals(await deliveryIds(two), two.map((p) => p.documentId));
});
