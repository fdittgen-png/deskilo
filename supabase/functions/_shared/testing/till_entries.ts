// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The entries the till writes into the books, as the posting engine answers
// them: what each connection's tests hand to their played target.
import type { Posting, PostingLine } from "../accounting_postings.ts";

/** One line: [amount] above zero is a debit, below zero a credit. */
const line = (key: string, amount: number): PostingLine => {
  const [role, qualifier] = key.split(":");
  return { role, qualifier: qualifier ?? null, debitCents: Math.max(amount, 0), creditCents: Math.max(-amount, 0) };
};

/** An entry of [lines] by mapping key and signed amount. */
const entry = (kind: string, journal: string, documentId: string, documentNumber: string, currency: string, lines: [string, number][]): Posting => ({
  kind,
  journal,
  date: "2026-02-12",
  documentId,
  documentNumber,
  currency,
  lines: lines.map(([key, amount]) => line(key, amount)),
});

/** The payment of [invoice] whose money lies on the accounts of [money]. */
export function receiptOn(invoice: Posting, money: Record<string, number>): Posting {
  const paid = Object.values(money).reduce((s, v) => s + v, 0);
  return entry("receipt", "bank", invoice.documentId, invoice.documentNumber, invoice.currency, [
    ...Object.entries(money),
    ["customers", -paid],
  ]);
}

/** The closed day at the till: two takings, one rate, two euros too little. */
export const tillDay = (currency: string): Posting =>
  entry("till_day", "other", "66666666-6666-4666-8666-666666666601", "TA-2026-0001", currency, [
    ["cash", 7730],
    ["card_receipts", 3970],
    ["revenue:standard", -9916],
    ["vat_output:standard", -1984],
    ["cash_difference", 200],
  ]);

/** The day at the till on which cash went back for a correction made before. */
export const tillDayWithCashBack = (currency: string): Posting =>
  entry("till_day", "other", "66666666-6666-4666-8666-666666666602", "TA-2026-0002", currency, [
    ["customers", 500],
    ["cash", -500],
  ]);

/** What was sold and taken back: a customer the till does not name is owed. */
export const tillCorrection = (currency: string): Posting =>
  entry("till_correction", "other", "66666666-6666-4666-8666-666666666603", "K-2026-0001", currency, [
    ["revenue:standard", 1000],
    ["vat_output:standard", 200],
    ["customers", -1200],
  ]);

/** The money of a correction given back on the card. */
export const tillRefund = (currency: string): Posting =>
  entry("till_refund", "other", "66666666-6666-4666-8666-666666666604", "K-2026-0001", currency, [
    ["customers", 1200],
    ["card_receipts", -1200],
  ]);

/** An invoice paid at the till in two ways, and the same money taken back. */
export const tillPayments = (invoice: Posting): Posting[] => {
  const lines: [string, number][] = [["cash", 3000], ["card_receipts", 2000], ["customers", -5000]];
  return [
    entry("till_payment", "bank", invoice.documentId, "Z-2026-0001", invoice.currency, lines),
    entry("till_payment_reversed", "bank", invoice.documentId, "Z-2026-0002", invoice.currency, lines.map(([k, v]) => [k, -v])),
  ];
};

/** The entries of a till that owe a customer nobody named. */
export const tillWithoutCustomer = (currency: string): Posting[] => [tillDayWithCashBack(currency), tillCorrection(currency), tillRefund(currency)];
