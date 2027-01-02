// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a refusal says of an invoice that could not be written: the facts the server names, and whose they are. Every
// page that sells reads them here, so that it names the same facts as the page of the invoices.
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../domain/invoice_missing.dart';
import 'issue_month_readiness.dart' show isBusinessEssential;

/// The keys [error] names where it refused an invoice for what it lacks; empty for every other error.
List<String> _keysOf(Object error) => serverErrorCode(error) != DkCode.dki01
    ? const []
    : [
        for (final key in (serverErrorDetails(error) ?? '').split(','))
          if (key.trim() case final named when named.isNotEmpty) named,
      ];

/// Whether [key] is a fact that somebody can complete: the seller's, the customer's, or one of their VAT.
bool _canBeCompleted(String key) =>
    key.startsWith('seller_') ||
    key.startsWith('buyer_') ||
    key.startsWith('vat_') ||
    switch (InvoiceMissing.fromWire(key)) {
      InvoiceMissing.exemptionReason || InvoiceMissing.viesUnverified => true,
      _ => false,
    };

/// The facts the invoice still lacks, as [error] names them; empty when something else refused it.
List<String> invoiceFactsMissingIn(Object error) => [
  for (final key in _keysOf(error))
    if (_canBeCompleted(key)) key,
];

/// Whether the business itself holds the invoice back that [error] refused: one of its own facts is missing, or it writes
/// no invoices to customers. The customer can change neither.
bool invoiceHeldByBusiness(Object error) => _keysOf(error).any(isBusinessEssential);
