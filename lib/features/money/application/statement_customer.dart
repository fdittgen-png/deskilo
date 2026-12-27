// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whom a statement of account is made out to.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../core/parties/joined_records.dart';

/// The document a statement of [customerId] takes its name, address and language from: the last one of [invoices] issued to
/// that record. While it has none, the last one of a record [joined] into it stands in, so that the paper names somebody.
Invoice? statementCustomerOf(List<Invoice> invoices, String customerId, JoinedRecords joined) {
  Invoice? latest(bool Function(Invoice) theirs) =>
      invoices.where(theirs).fold(null, (last, i) => last == null || i.issuedAt.isAfter(last.issuedAt) ? i : last);
  final records = joined.recordsOf(customerId);
  return latest((i) => i.memberId == customerId) ?? latest((i) => records.contains(i.memberId));
}
