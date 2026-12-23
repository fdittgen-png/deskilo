// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The matches of the demo as the books read them: with the parts in which a credit note was paid back, and with what
// an invoice paid from a kept credit, as accounting_source_snapshot_v1 tells them.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../demo_money.dart';

/// Every match of [m] with the facts the books need beside its sum.
Map<String, InvoiceMatch> demoBookMatches(DemoMoney m) => matchesWithRefunds({
  for (final MapEntry(key: id, value: match) in m.invoiceMatchesStore.entries)
    id: match.copyWith(
      keptCreditCents: (m.invoiceMatchPaymentsStore[id] ?? const [])
          .where((p) => !p.pending && m.keptRefundCredits.contains(p.paymentLedgerId))
          .fold(0, (sum, p) => sum + p.paidCents),
    ),
}, m.creditNoteRefundsStore);
