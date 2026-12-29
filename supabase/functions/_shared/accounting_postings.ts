// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a connection delivery carries: the postings of a period as the
// posting engine answers them (`compute_postings`), one per document event,
// each balanced to the cent. Every adapter serialises the same postings,
// so a target never sees a second computation of a document. This module
// reads the engine's answer, names the mapping keys a posting's lines use
// and digests a posting's content; the adapters (`accounting_pennylane.ts`,
// `accounting_quickbooks.ts`) turn a posting into their target's objects.

import type { AccountingMap, MapNeed, RemoteAdapter } from "./accounting_delivery.ts";
import { toMajor } from "./money.ts";

export interface PostingLine {
  /** The book role (`customers`, `revenue`, `vat_output`, ...). */
  role: string;
  /** The rate group or provider of a qualified role, null for the base. */
  qualifier: string | null;
  debitCents: number;
  creditCents: number;
}

/** One entry of the books: one document event, one date, one journal. */
export interface Posting {
  /** The journal by its name in the engine (`sales`, `bank`, ...). */
  journal: string;
  /** The document event (`invoice`, `credit_note`, `receipt`, ...). */
  kind: string;
  /** YYYY-MM-DD. */
  date: string;
  documentId: string;
  documentNumber: string;
  currency: string;
  lines: PostingLine[];
  /** YYYY-MM-DD: the value date of the bank statement line a receipt was
   * reconciled with (#2380); absent when no line is linked. Not part of the
   * posting's digest or its delivery identity: it changes what a target is
   * told, never which document it is. */
  valueDate?: string;
  /** The reference the bank gave that line; absent when it has none. */
  bankReference?: string;
  /** #2371 — a sale's tax as it was frozen at issue (`invoices.vat_totals`,
   * one entry per rate with its components where it has them, 0423),
   * handed over by the delivery when the target asks
   * (`PostingAdapter.needsFrozenTax`); absent when not read. Not part of the
   * digest: it restates the issued document. */
  taxBreakdown?: TaxEntry[];
}

/** One tax of a sale as frozen at issue: a component of a combined rate
 * (GST, QST). Magnitudes, in minor units. */
export interface TaxComponent {
  percent: number;
  baseCents: number;
  taxCents: number;
}

/** One entry of a sale's frozen breakdown: a rate, its net and tax, and its
 * components (the entry itself when it has none). Magnitudes. */
export interface TaxEntry {
  percent: number;
  netCents: number;
  taxCents: number;
  components: TaxComponent[];
}

/** The frozen breakdown of an invoice's `vat_totals`; null when it is
 * absent or not that shape — never taken for a sale without tax. An empty
 * list is what the invoice froze: no tax. */
export function taxBreakdownOf(vatTotals: unknown): TaxEntry[] | null {
  if (!Array.isArray(vatTotals)) return null;
  const num = (v: unknown): number | null => (typeof v === "number" && Number.isFinite(v) ? v : null);
  const out: TaxEntry[] = [];
  for (const raw of vatTotals) {
    if (typeof raw !== "object" || raw === null) return null;
    const e = raw as Record<string, unknown>;
    const [percent, net, tax] = [num(e.percent), num(e.net_cents), num(e.vat_cents)];
    if (percent === null || net === null || tax === null) return null;
    const components: TaxComponent[] = [];
    if (Array.isArray(e.components) && e.components.length > 0) {
      for (const c of e.components as Record<string, unknown>[]) {
        const [cp, cb, ct] = [num(c.percent), num(c.base_cents), num(c.tax_cents)];
        if (cp === null || cb === null || ct === null) return null;
        components.push({ percent: cp, baseCents: Math.abs(cb), taxCents: Math.abs(ct) });
      }
    } else {
      components.push({ percent, baseCents: Math.abs(net), taxCents: Math.abs(tax) });
    }
    out.push({ percent, netCents: Math.abs(net), taxCents: Math.abs(tax), components });
  }
  return out;
}

/** The third party of a posted document (`posting_parties`). */
export interface PostingParty {
  /** `member` or `supplier`. */
  kind: string;
  number: string;
  name: string;
}

/** What stops the postings of a period (`compute_postings` blockers). */
export interface PostingBlocker {
  block: string;
  subject: string;
}

const text = (v: unknown): string => (typeof v === "string" ? v : "");
const cents = (v: unknown): number => {
  const n = typeof v === "number" ? v : Number(v);
  if (!Number.isSafeInteger(n) || n < 0) throw new Error(`not an amount in cents: ${v}`);
  return n;
};

/** The engine's answer as postings and blockers; throws on another shape. */
export function postingsOf(raw: unknown): { postings: Posting[]; blockers: PostingBlocker[] } {
  if (typeof raw !== "object" || raw === null) throw new Error("compute_postings: no answer");
  const body = raw as Record<string, unknown>;
  const list = (v: unknown): Record<string, unknown>[] =>
    Array.isArray(v) ? v.filter((x) => typeof x === "object" && x !== null) as Record<string, unknown>[] : [];
  return {
    postings: list(body.postings).map((p) => ({
      journal: text(p.journal),
      kind: text(p.kind),
      date: text(p.date),
      documentId: text(p.document_id),
      documentNumber: text(p.document_number),
      currency: text(p.currency).toUpperCase(),
      ...(text(p.value_date) ? { valueDate: text(p.value_date) } : {}),
      ...(text(p.bank_reference) ? { bankReference: text(p.bank_reference) } : {}),
      lines: list(p.lines).map((l) => ({
        role: text(l.role),
        qualifier: text(l.qualifier) || null,
        debitCents: cents(l.debit_cents ?? 0),
        creditCents: cents(l.credit_cents ?? 0),
      })),
    })),
    blockers: list(body.blockers).map((b) => ({ block: text(b.block), subject: text(b.subject) })),
  };
}

/** The mapping key of a line's role: `revenue:standard`, `bank`. */
export function roleKey(line: Pick<PostingLine, "role" | "qualifier">): string {
  return line.qualifier ? `${line.role}:${line.qualifier}` : line.role;
}

/** The `account` needs of every line of [posting], once each. */
export function accountNeeds(posting: Posting): MapNeed[] {
  return [...new Set(posting.lines.map(roleKey))].map((key) => ({ kind: "account" as const, key }));
}

/** The roles a payment's money can lie on: the bank, the drawer, the card
 * receipts still to come, and a payment provider that owes it. */
const MONEY_ROLES = new Set(["bank", "cash", "card_receipts", "clearing"]);

/** What a person does about a payment of [posting] that [target] did not get. */
export const enterPaymentByHand = (target: string): string => `Nothing was sent. Enter this payment in ${target} by hand.`;

/** Where the money of a receipt or a refund lies: its one account by its
 * mapping key with the whole amount, or why it is not one payment. */
export type PaymentMoney = { key: string; role: string; cents: number } | { refused: string };

/** The money of [posting], a receipt or a refund, for a target that keeps a
 * payment on one account. Money on several accounts is refused with each
 * amount named: a part or a payment of nothing is never answered. */
export function paymentMoney(posting: Posting, target: string): PaymentMoney {
  const sums = new Map<string, { role: string; cents: number }>();
  for (const l of posting.lines) {
    if (!MONEY_ROLES.has(l.role)) continue;
    const held = sums.get(roleKey(l));
    sums.set(roleKey(l), { role: l.role, cents: (held?.cents ?? 0) + l.debitCents - l.creditCents });
  }
  const accounts = [...sums].filter(([, a]) => a.cents !== 0);
  if (accounts.length > 1) {
    const parts = accounts.map(([key, a]) => `${key} ${toMajor(Math.abs(a.cents), posting.currency)}`).join(", ");
    return { refused: `the money of this payment lies on several accounts (${parts}); a payment in ${target} has one. ${enterPaymentByHand(target)}` };
  }
  const debits = posting.lines.reduce((s, l) => s + l.debitCents, 0);
  if (accounts.length === 0 || Math.abs(accounts[0][1].cents) !== debits) {
    return { refused: `this payment does not name one account for all of its money. ${enterPaymentByHand(target)}` };
  }
  const [key, { role }] = accounts[0];
  return { key, role, cents: debits };
}

/** The account needs of a payment. Money on several accounts asks for none:
 * mapping them would not make it one payment, so its reason is said at once. */
export function paymentNeeds(posting: Posting, target: string): MapNeed[] {
  const money = paymentMoney(posting, target);
  return "refused" in money ? [] : [{ kind: "account", key: money.key }];
}

/** Why [target], which keeps what is owed per customer, cannot take a till
 * entry that owes one: the till sells to people it does not name. Null for
 * any other entry, or when somebody stands behind it. */
export function tillNamesNoCustomer(posting: Posting, party: PostingParty | undefined, target: string): string | null {
  if (!posting.kind.startsWith("till_") || party?.number) return null;
  const owed = posting.lines.filter((l) => l.role === "customers");
  if (owed.length === 0) return null;
  const amount = Math.abs(owed.reduce((s, l) => s + l.debitCents - l.creditCents, 0));
  return `the till names no customer for ${toMajor(amount, posting.currency)}, and ${target} keeps what is owed per customer. Nothing was sent. Enter it in ${target} by hand.`;
}

/** Debits equal credits, exactly, over at least two lines. */
export function balanced(posting: Posting): boolean {
  let debit = 0;
  let credit = 0;
  for (const l of posting.lines) {
    debit += l.debitCents;
    credit += l.creditCents;
  }
  return posting.lines.length >= 2 && debit === credit;
}

/** The sha256 of a posting's content, lowercase hex: its event, its day,
 * its document and its lines by role and amount. The local chart's account
 * codes and the connection's mappings are not part of it, so a changed
 * mapping is not a changed document. */
export async function postingSha256(posting: Posting): Promise<string> {
  const canonical = JSON.stringify([
    posting.journal,
    posting.kind,
    posting.date,
    posting.documentId,
    posting.documentNumber,
    posting.currency,
    posting.lines.map((l) => [l.role, l.qualifier ?? "", l.debitCents, l.creditCents]),
  ]);
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(canonical));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/** What an adapter is given for one run. */
export interface AdapterContext {
  fetch: typeof fetch;
  /** The connection's secrets from Vault (`access_token`). */
  secrets: Record<string, string>;
  /** The remote company the connection reaches, '' when none is named. */
  tenant: string;
  /** The connection's target id. */
  targetId: string;
  env: (name: string) => string | undefined;
  /** Whether [code] is an EU member state as the tax reference's
   * `eu_member` rows say (`is_eu_country`); null when it could not be
   * asked. Given where a target's company may be in any member state. */
  isEuCountry?: (code: string) => Promise<boolean | null>;
  /** #4003 — the business's own journal code of each posting journal
   * (sales, bank, purchases, other), read from `workspaces.accounting_journals`
   * through [journalCodesOf]; absent when the business set none: the
   * standard codes apply. */
  journals?: Record<string, string>;
}

/** #4003 — the business's journal codes by posting journal, from the value
 * stored in `workspaces.accounting_journals` (`{role: {code, label}}`), or
 * undefined when none is stored or it is not whole (all four journals, each
 * with a code and a label): then the standard codes apply. The same rule as
 * the app's `FecJournals.fromJson` (a stored value is whole or ignored, never
 * cleaned into another journal); an empty code is never taken. */
export function journalCodesOf(stored: unknown): Record<string, string> | undefined {
  if (typeof stored !== "object" || stored === null || Array.isArray(stored)) return undefined;
  const value = stored as Record<string, unknown>;
  // The app's role `misc` is the posting engine's journal `other`.
  const roles: [string, string][] = [["sales", "sales"], ["bank", "bank"], ["purchases", "purchases"], ["misc", "other"]];
  const codes: Record<string, string> = {};
  for (const [role, journal] of roles) {
    const entry = value[role];
    if (typeof entry !== "object" || entry === null) return undefined;
    const { code, label } = entry as Record<string, unknown>;
    if (typeof code !== "string" || typeof label !== "string" || code.trim() === "") return undefined;
    codes[journal] = code;
  }
  return codes;
}

/** #4003 — the code of the target's journal for the posting journal
 * [journal]: the business's when set, else the [standard] code of the
 * target's table; never empty when the standard has one. */
export function journalCode(
  ctx: Pick<AdapterContext, "journals">,
  journal: string,
  standard: Record<string, string>,
): string {
  const own = ctx.journals?.[journal];
  return own !== undefined && own.trim() !== "" ? own : standard[journal] ?? "";
}

/** A target that takes postings through the delivery kit. */
export interface PostingAdapter {
  /** Asked once before a run's first document (and after a sign-in): why
   * the target cannot take a delivery now, or null. */
  prepare(): Promise<string | null>;
  /** The mapping keys [posting] needs on this target. */
  needs(posting: Posting): MapNeed[];
  /** The readback and create of [posting] for the kit. [credited] is the
   * legal number of the invoice a credit note corrects, when it names one. */
  remote(posting: Posting, party: PostingParty | undefined, maps: AccountingMap[], credited?: string): RemoteAdapter;
  /** A target whose redirect names no company: the one company the
   * sign-in authorised, read with the new token, or why there is not one. */
  signedInTenant?(): Promise<{ tenant: string } | { refused: string }>;
  /** #2371 — whether its readback checks a sale's tax against the frozen
   * breakdown: the delivery then reads it and sets `taxBreakdown`. */
  needsFrozenTax?: boolean;
}

/** The remote id or code a mapping of [kind] [key] names, '' when none. */
export function mapped(maps: AccountingMap[], kind: AccountingMap["kind"], key: string): string {
  const m = maps.find((x) => x.kind === kind && x.key === key);
  return m ? (m.remoteId || m.remoteCode) : "";
}

/** The document events a document can have several of on one day: two
 * payments of one invoice, two refunds of one credit note. A till session
 * over midnight books one day close on two days, and one invoice can be paid
 * at the till and taken back there more than once. */
const SEVERAL_A_DAY = new Set(["receipt", "refund", "till_day", "till_payment", "till_payment_reversed"]);

const hex = async (text: string): Promise<string> =>
  [...new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)))]
    .map((b) => b.toString(16).padStart(2, "0")).join("");

/** The document id each posting is delivered under, in order. A receipt
 * or a refund names its document (the invoice) together with its amount
 * and its rank among equal ones of that day, so two payments of one
 * invoice on one day are two deliveries; a later payment of another
 * amount never renames an earlier one. Every other event is its document. */
export async function deliveryIds(postings: Posting[]): Promise<string[]> {
  const seen = new Map<string, number>();
  const ids: string[] = [];
  for (const p of postings) {
    if (!SEVERAL_A_DAY.has(p.kind)) {
      ids.push(p.documentId);
      continue;
    }
    const amount = p.lines.reduce((s, l) => s + l.debitCents, 0);
    const group = `${p.kind}|${p.documentId}|${p.date}|${amount}`;
    const rank = seen.get(group) ?? 0;
    seen.set(group, rank + 1);
    const h = await hex(`${group}|${rank}`);
    // A name-based UUID (version 5 layout, RFC 9562 §5.5).
    ids.push(
      `${h.slice(0, 8)}-${h.slice(8, 12)}-5${h.slice(13, 16)}-${
        ((parseInt(h[16], 16) & 0x3) | 0x8).toString(16)
      }${h.slice(17, 20)}-${h.slice(20, 32)}`,
    );
  }
  return ids;
}
