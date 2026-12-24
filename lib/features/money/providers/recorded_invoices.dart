// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The invoices as the pages show them while the app is being filmed. The archive keeps the server's own words, because
// the same invoice is printed, mailed, sent as an e-invoice and kept: an invented name in a document is worse than a
// true one on a page. The key is the customer's id, as for a billing customer, so that one customer has one invented
// name in the invoices, on their page and in the choice fields.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';

import '../../../core/failure/app_failure.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import 'invoice_book_providers.dart';
import 'invoice_by_id_provider.dart';

/// The invoices as a page shows them: [invoicesProvider]'s own answer, and while the app is being filmed the same
/// answer with its customers invented. It waits, fails and refreshes exactly as the archive does.
final shownInvoicesProvider = Provider<AsyncValue<List<Invoice>>>((ref) {
  final read = ref.watch(invoicesProvider);
  return ref.watch(recordingPrivacyProvider) ? read.whenData(_recordingInvoices) : read;
}, name: 'shownInvoicesProvider');

/// One invoice as its page shows it when the list does not have it: [invoiceByIdProvider]'s own answer, with its customer
/// invented while the app is being filmed.
final shownInvoiceByIdProvider = Provider.autoDispose.family<AsyncValue<Invoice?>, String>((ref, invoiceId) {
  final read = ref.watch(invoiceByIdProvider(invoiceId));
  return ref.watch(recordingPrivacyProvider) ? read.whenData((i) => i == null ? null : recordingInvoice(i)) : read;
}, name: 'shownInvoiceByIdProvider');

/// The same invoices for a page that waits for them once, as a search or a tap does.
final shownInvoicesReadProvider = Provider<Future<List<Invoice>>>((ref) {
  final read = ref.watch(invoicesProvider.future);
  return ref.watch(recordingPrivacyProvider) ? read.then(_recordingInvoices) : read;
}, name: 'shownInvoicesReadProvider');

/// The invoice [id] a page showed is not among those the server sent: the action on it is refused before anything is
/// printed, sent or stored.
class InvoiceNotInArchive implements TypedRefusal {
  /// Names the invoice by its [id] only: the text may reach a log.
  const InvoiceNotInArchive(this.id);

  /// The invoice asked for.
  final String id;

  @override
  String toString() => 'InvoiceNotInArchive($id)';
}

/// Every invoice of [invoices] as a recording shows it.
List<Invoice> _recordingInvoices(List<Invoice> invoices) => [for (final i in invoices) recordingInvoice(i)];

/// [invoice] with everything its customer could be found by replaced, and the people who issued or voided it invented.
/// Its number, days, lines and amounts stay, and so does the business that sells.
@visibleForTesting
Invoice recordingInvoice(Invoice invoice) {
  final key = invoice.memberId.isEmpty ? invoice.id : invoice.memberId;
  return invoice.copyWith(
    memberName: recordingName(key, invoice.memberName),
    memberAddress: _recordedAddress(key, invoice.memberAddress),
    buyerParty: switch (invoice.buyerParty) {
      null => null,
      final buyer => _recordedBuyer(key, buyer),
    },
    issuerName: recordingName(invoice.issuerMemberId ?? invoice.issuerName, invoice.issuerName),
    voidedByName: recordingName(invoice.voidedByName, invoice.voidedByName),
  );
}

/// The address block [real] as the invented one of [key]: it is one text, so it is replaced whole.
String _recordedAddress(String key, String real) {
  if (real.trim().isEmpty) return '';
  final shown = recordingContact(key, street: real, postalCode: real);
  return '${shown.street}\n${shown.postalCode} ${recordingTown(key, real)}';
}

/// The buyer an invoice froze, invented; the country, the tax regime and what is no identity stay.
InvoiceParty _recordedBuyer(String key, InvoiceParty buyer) {
  final shown = recordingContact(
    key,
    street: buyer.street,
    postalCode: buyer.postalCode,
    phone: buyer.phone,
    email: buyer.email,
  );
  final registered = recordingRegistration(key, vatId: buyer.vatId, legalId: buyer.legalId);
  return buyer.copyWith(
    name: recordingName(key, buyer.name),
    company: recordingName(key, buyer.company),
    person: recordingName(key, buyer.person),
    street: shown.street,
    postalCode: shown.postalCode,
    city: recordingTown(key, buyer.city),
    vatId: registered.vatId,
    legalId: registered.legalId,
    email: shown.email,
    phone: shown.phone,
    // the address e-invoices are delivered to is a public registration too
    endpointId: recordingRegistration(key, vatId: '', legalId: buyer.endpointId).legalId,
    // words the customer gave for their own books, which may name somebody
    reference: recordingReference(buyer.reference),
    orderReference: recordingReference(buyer.orderReference),
    // a representative is somebody else's name, address and number
    taxRepresentative: null,
  );
}
