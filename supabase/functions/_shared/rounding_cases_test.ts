// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5120 -- the Edge side of the one table of how an amount is read and
// rounded (test/fixtures/rounding_cases.json), the table the app
// (test/parity/rounding_cases_test.dart) and the server
// (supabase/tests/database/926_rounding_case_parity.sql) answer too. The
// Edge functions round nothing: they carry a currency's minor digits and
// a machine payload's exact minor units, so those two stages are theirs.
import { assertEquals } from "jsr:@std/assert@1";
import { exponentOf, toMajor, toMinor } from "./money.ts";

const table = JSON.parse(
  Deno.readTextFileSync(
    new URL("../../../test/fixtures/rounding_cases.json", import.meta.url),
  ),
) as {
  currencies: { code: string; minor_digits: number | null }[];
  amounts: {
    id: string;
    currency: string;
    major: string;
    minor: number | null;
    why: string;
  }[];
};

Deno.test("every currency has the minor digits of the table, an unreviewed one none", () => {
  for (const c of table.currencies) {
    assertEquals(exponentOf(c.code), c.minor_digits, c.code);
  }
});

Deno.test("a machine payload is read exactly or refused, never rounded", () => {
  for (const a of table.amounts) {
    assertEquals(toMinor(a.major, a.currency), a.minor, `${a.id}: ${a.why}`);
    if (a.minor !== null) {
      // and written back as text the same reader takes to the same minor units
      assertEquals(
        toMinor(toMajor(a.minor, a.currency), a.currency),
        a.minor,
        `${a.id} round trip`,
      );
    }
  }
});
