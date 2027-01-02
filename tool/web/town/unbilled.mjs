// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money that leaves the bank although nobody sends a bill for it: wages, what an owner takes out, taxes, the rate of a loan.
// The scenario writes a document for each; the app has the movement of the bank, which is set aside with what it is.

/** What such a document says, and the kind of a movement that is set aside, by the key of its text. */
const KINDS = [
  [/ · payroll|overtime \d|remuneration/, 'bankSetAsideKindOther'],
  [/withdrawal \w+$|^Partner advance/, 'bankSetAsideKindPrivate'],
  [/^VAT \w+$|[Cc]ontributions/, 'bankSetAsideKindTax'],
  [/^Chargeback debited/, 'bankSetAsideKindReturned'],
  [/loan · principal|not a cost$/, 'bankSetAsideKindOther'],
];

/** The kind under which the payment of a document with the words [description] is set aside, or undefined where a bill stands behind it. */
export const asideOf = (description) => KINDS.find(([said]) => said.test(description ?? ''))?.[1];
