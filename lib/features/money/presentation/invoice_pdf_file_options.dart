// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an invoice's PDF is made from besides the invoice itself.
import 'dart:typed_data';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../domain/invoice_balance.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/invoice_print_people.dart';
import '../providers/money_workspace_seam.dart' show Workspace;

/// An invoice printed behind the one that took it over, with what its own
/// paper is made from: the same facts as when it is printed alone.
typedef RegroupedInvoice = ({Invoice invoice, InvoicePdfFileOptions options});

/// What [buildInvoicePdfFile] renders besides the invoice itself.
class InvoicePdfFileOptions {
  const InvoicePdfFileOptions({
    required this.reference,
    this.proforma = false,
    this.copy = false,
    this.facturXml = '',
    this.colorProfile,
    this.template = InvoicePdfTemplate.empty,
    this.workspace,
    this.reportImage,
    this.settledIn = '',
    this.annexInvoices = const [],
    this.memberTerms,
    this.dueAt,
    this.memberCapacity,
    this.balance,
    this.owed,
    this.credited,
    this.people = const InvoicePrintPeople(),
  });

  /// The workspace's own tax reference the document's mentions are stated on.
  final TaxReferenceSet reference;
  final bool proforma;
  final bool copy;
  final String facturXml;
  final Uint8List? colorProfile;
  final InvoicePdfTemplate template;
  final Workspace? workspace;

  /// #488 — resolves ![name] references; null renders without images.
  final Future<Uint8List?> Function(String name)? reportImage;

  /// #831 — the stamp of a regrouped source ('' otherwise); the callers
  /// with a ref build it with [settledStampOf].
  final String settledIn;

  /// #837 — the invoices this one regrouped, appended after its own
  /// pages as documentation. The caller resolves them, because only it
  /// holds the archive; each is stamped with this document's number.
  final List<RegroupedInvoice> annexInvoices;

  /// Who issued it and for whom; callers with a ref pass [invoicePrintPeopleOf].
  final InvoicePrintPeople people;

  /// #881 — the member's own conditions; callers holding a ref pass
  /// memberTermsFor(ref, invoice.memberId).
  final PaymentTerms? memberTerms;

  /// #910 — the settlement date the document must state; callers
  /// holding a ref pass what `invoiceDueAt` answers.
  final DateTime? dueAt;

  /// #1916 — an unissued document's customer capacity; callers holding a
  /// ref pass memberCapacityFor(ref, invoice.memberId).
  final String? memberCapacity;

  /// #4892 — what the invoice still owes (`invoiceBalanceFor`): once
  /// something was paid or credited, a copy prints it; null for an original.
  final InvoiceBalance? balance;

  /// What is still to pay today, for the payment code alone (`owedNow`): an
  /// original prints no balance, but its code must not ask for more than is
  /// owed. Null, when the payments are not known, prints no code.
  final InvoiceBalance? owed;

  /// The invoice a credit note corrects (`creditedInvoiceOf`), for its number and day; null on any other document.
  final Invoice? credited;
}
