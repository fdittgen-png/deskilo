// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An issued invoice of a linked customer goes straight to the business that customer is. What the server answers, and
// which customers it can go to.
import 'billing_party_link.dart';

/// What became of one delivery.
enum LinkedDeliveryState {
  /// The other business has it.
  delivered,

  /// The two businesses are not linked both ways.
  noLink,

  /// The other business does not take invoices here.
  noPurchases,

  /// A copy of a business delivers nothing.
  copy,

  /// No answer, or an error: it may be sent again under the same request.
  unanswered,
}

/// Delivers the seller's issued invoices to linked businesses, and says which were delivered.
abstract interface class LinkedInvoiceRepository {
  /// Delivers the invoice [invoiceId] once under [requestId]; asked again for the same invoice it is delivered already.
  Future<LinkedDeliveryState> deliver(String invoiceId, String requestId);

  /// The day each delivered invoice of [workspaceId] went; null on a server that knows no deliveries.
  Future<Map<String, DateTime>?> deliveriesOf(String workspaceId);
}

/// The confirmed links among [links], by the customer they belong to. A customer linked to more than one business is left
/// out: which of them an invoice would go to could not be said.
Map<String, BillingPartyLink> confirmedLinks(Iterable<BillingPartyLink> links) {
  final one = <String, BillingPartyLink>{};
  final several = <String>{};
  for (final l in links.where((l) => l.state == BillingPartyLinkState.confirmed)) {
    if (one.containsKey(l.subjectId)) several.add(l.subjectId);
    one[l.subjectId] = l;
  }
  return one..removeWhere((customer, _) => several.contains(customer));
}
