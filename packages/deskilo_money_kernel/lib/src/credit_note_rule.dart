// SPDX-License-Identifier: AGPL-3.0-or-later

/// Whether a document of [totalMinor] is a credit note: it gives money back, or it comes to zero and [creditsInvoice], that
/// is, it names an invoice it credits. Goods given back together with the line that took their deposit off can cancel out,
/// and an invoice of zero credits none. The one rule for the documents of a business and for a person's own finances.
bool isCreditNoteTotal(int totalMinor, {required bool creditsInvoice}) =>
    totalMinor < 0 || (totalMinor == 0 && creditsInvoice);
