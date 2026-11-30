// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4558 -- a document that must cite another invoice (a credit note's BG-3)
// is about to be built, and that invoice could not be read. Thrown before the
// document is made; `runGuarded` answers it with a sentence, so nothing leaves
// without the reference and the person is told why.
import '../failure/app_failure.dart';

class ReferencedInvoiceUnknown implements TypedRefusal {
  const ReferencedInvoiceUnknown(this.invoiceId);

  /// The invoice that could not be read.
  final String invoiceId;

  @override
  String toString() => 'referenced invoice $invoiceId unknown';
}
