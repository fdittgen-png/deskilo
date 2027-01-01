// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4269 -- what a document is, for the books it is written into. A document
// is a credit note, a sale reversed, when it credits an invoice or gives back
// more than it charges. A monthly invoice whose netted payments and credits are
// larger than its charges has a negative total, but it is still a sale (its
// charges) beside the money that had already arrived (its netted credits): it
// is booked as that, never as an "Avoir" whose charges are reversed a second
// time. #5850 -- a month without charges is no sale at all, only the money.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

extension DocumentBooking on Invoice {
  /// Whether the books write this document as a credit note.
  bool get reversesSale => isCreditNote && (creditOfInvoiceId != null || chargesCents < 0);
}
