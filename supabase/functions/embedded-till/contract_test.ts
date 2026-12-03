// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4452 (E01A) terminal_contract_fixture_parity, terminal_money_boundary and terminal_protocol_evolution, as the TypeScript
// adapter reads contracts/embedded_till/v1: the same files the Dart producer (test/features/money/embedded_till_contract_test.dart)
// and the board's C host test read, with the same answers and the same digests.
import { assert, assertEquals, assertThrows } from "jsr:@std/assert@1";
import { type ExactValue, parseExact, stringifyExact } from "../_shared/exact_json.ts";
import {
  amountOf,
  amountSum,
  CanonicalRefused,
  canonicalDigest,
  canonicalJson,
  catalogueProfile,
  checkProtocol,
  ContractRefused,
  enrollmentMajor,
  exponentOk,
  quantityOf,
} from "./contract.ts";

type Doc = { [key: string]: ExactValue };
const READ = { maxBytes: 1 << 20, maxDepth: 32, maxValues: 100_000 };

async function fixture(name: string): Promise<Doc> {
  const url = new URL(`../../../contracts/embedded_till/v1/fixtures/${name}.json`, import.meta.url);
  return parseExact(await Deno.readTextFile(url), READ) as Doc;
}
const rows = (v: ExactValue) => v as Doc[];

Deno.test("terminal_contract_fixture_parity: every vector's canonical text and digest", async () => {
  const f = await fixture("canonical_vectors");
  for (const v of rows(f.vectors)) {
    assertEquals(canonicalJson(v.input), v.canonical, String(v.name));
    assertEquals(await canonicalDigest(v.input), v.sha256, String(v.name));
  }
});

Deno.test("terminal_contract_fixture_parity: a null and a float are refused, never written", async () => {
  const f = await fixture("canonical_vectors");
  for (const r of rows(f.refuse)) {
    assertThrows(() => canonicalJson(parseExact(String(r.input_json), READ)), CanonicalRefused, undefined, String(r.name));
  }
});

Deno.test("terminal_money_boundary: amounts, quantities, exponents and checked sums", async () => {
  const m = await fixture("money_vectors");
  for (const a of rows(m.amounts)) assertEquals(amountOf(a.text) !== null, a.valid, `amount "${a.text}"`);
  for (const q of rows(m.quantities)) assertEquals(quantityOf(q.text) !== null, q.valid, `quantity "${q.text}"`);
  for (const e of rows(m.exponents)) assertEquals(exponentOk(e.value), e.valid, `exponent ${e.value}`);
  for (const s of rows(m.sums)) assertEquals(amountSum(amountOf(s.a)!, amountOf(s.b)!) !== null, s.ok, `${s.a} + ${s.b}`);
});

Deno.test("terminal_money_boundary: amounts above 2^53 keep every digit", () => {
  for (const t of ["9007199254740991", "9007199254740992", "9007199254740993", "9223372036854775807", "-9223372036854775808"]) {
    assertEquals(amountOf(t)?.toString(), t);
  }
});

Deno.test("terminal_protocol_evolution: each case accepted or refused with its code", async () => {
  const p = await fixture("protocol_cases");
  const implemented = new Set(rows(p.implements) as unknown as string[]);
  for (const c of rows(p.cases)) {
    const doc = c.document as Doc;
    if (c.expect === "accept") {
      checkProtocol(doc, implemented);
      continue;
    }
    const e = assertThrows(() => checkProtocol(doc, implemented), ContractRefused, undefined, String(c.name));
    assert(e instanceof ContractRefused);
    assertEquals(`${e.outcome}:${e.code}`, c.expect, String(c.name));
  }
});

Deno.test("terminal_profile_projection: a catalogue's profile, its capabilities and its digest", async () => {
  const f = await fixture("profile_cases");
  for (const c of rows(f.cases)) {
    assertEquals(stringifyExact(await catalogueProfile(c.catalogue)), stringifyExact(c.profile), String(c.name));
  }
});

Deno.test("terminal_protocol_evolution: the protocol a board names at enrollment", async () => {
  const p = await fixture("protocol_cases");
  for (const e of rows(p.enrollment)) {
    const want = e.major === null ? null : Number(e.major);
    assertEquals(enrollmentMajor(e.protocol), want, stringifyExact(e.protocol));
  }
});
