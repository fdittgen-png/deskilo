// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the e-invoice inbox of the demo space, seeded.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../data/einvoice_inbox_repository.dart';
import 'demo_purchasing_domain.dart';

/// The supplier invoices that arrived by e-invoice: one waiting, one matched
/// to an expense, one refused because it is not addressed to this space.
void seedDemoInbox(FakeEInvoiceInboxRepository inbox, DateTime today) {
  String ago(int days) => isoDay(today.subtract(Duration(days: days)));
  inbox.documents.addAll([
    InboxDocument(
      id: 'demo-inbox-telecom',
      number: 'OT-2026-4411',
      issueDate: ago(3),
      currency: 'EUR',
      supplierName: 'Opale Télécom',
      grossCents: 5880,
      // #5207 -- the invoice the Demo turns into a purchase draft.
      netCents: 4900,
      taxCents: 980,
      // Due in 27 days: a day before today, counted backwards.
      dueDate: ago(-27),
      status: InboxStatus.received,
      supplierId: 'demo-supplier-telecom',
      supplierNumber: '3',
    ),
    InboxDocument(
      id: 'demo-inbox-cleaning',
      number: 'NC-8810',
      issueDate: ago(9),
      currency: 'EUR',
      supplierName: 'Net & Clair SARL',
      grossCents: 14400,
      status: InboxStatus.matched,
      supplierId: 'demo-supplier-cleaning',
      supplierNumber: '2',
    ),
    InboxDocument(
      id: 'demo-inbox-unknown',
      number: 'X-77',
      issueDate: ago(20),
      currency: 'EUR',
      supplierName: 'Fournitures Express',
      grossCents: 23750,
      status: InboxStatus.rejected,
      rejectReason: 'Not addressed to this space',
    ),
  ]);
}
