// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether an empty journal is the truth of a year or documents are missing.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'generic_journal_export.dart';

/// [read], or its refusal when it posted nothing while [invoices] holds
/// documents of its period that the books must carry.
GenericJournal refusedWhenEmpty(GenericJournal read, List<Invoice> invoices) {
  if (read is! JournalPosted || read.postings.isNotEmpty) return read;
  final last = DateTime(read.year.to.year, read.year.to.month, read.year.to.day + 1);
  // Voided documents and settlements are never booked: they miss nothing.
  final missing = invoices.where(
    (i) =>
        !i.isVoided &&
        i.kind != InvoiceKind.settlement &&
        !i.issuedAt.isBefore(read.year.from) &&
        i.issuedAt.isBefore(last),
  );
  return missing.isEmpty ? read : JournalNothingPosted(missing.length);
}
