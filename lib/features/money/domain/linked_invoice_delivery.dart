// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An issued invoice of a linked customer goes straight to the business that customer is. What the server answers, and
// which customers it can go to.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../core/text/collation.dart';
import 'billing_party_link.dart';

/// What became of one delivery.
enum LinkedDeliveryState {
  /// The other business has it.
  delivered,

  /// The two businesses are not linked both ways.
  noLink,

  /// The other business does not take invoices here.
  noPurchases,

  /// One of the two is a test business and the other is not.
  copy,

  /// The customer is linked with more than one business, and none was chosen.
  choose,

  /// The invoice, or the one it credits, is at another business, which the answer names.
  otherBusiness,

  /// The link with the business that has the credited invoice has ended; the answer names that business.
  ended,

  /// No answer, or an error: it may be sent again under the same request.
  unanswered,
}

/// What the server says of one delivery, and the business it names with it: where the invoice belongs, or whose link has ended.
typedef LinkedAnswer = ({LinkedDeliveryState state, String business});

/// What became of a delivered invoice at the other business. None of these says that it was booked or paid.
enum LinkedBecame {
  /// It was handed over, and no more is told.
  handedOver,

  /// Nobody there has opened it yet.
  unopened,

  /// It was refused there, on a day and for a reason.
  refused,
}

/// The first delivery of one invoice: when it went, and to which business.
class LinkedInvoiceDelivery {
  /// The delivery [at] this moment to [business], whose id is [businessId].
  const LinkedInvoiceDelivery(this.at, {this.businessId, this.business = '', this.became, this.refusedOn, this.refusedReason = ''});

  final DateTime at;

  /// Null when the business is gone, and on a server that does not say it.
  final String? businessId;

  /// Its name; empty on a server that does not say it.
  final String business;

  /// What became of it; null on a server that does not say it.
  final LinkedBecame? became;

  /// The day it was refused, in the seller's calendar, and the reason as plain text; null and empty otherwise.
  final DateTime? refusedOn;
  final String refusedReason;

  /// This delivery with [reason] as the reason it was refused for; everything else kept.
  LinkedInvoiceDelivery withReason(String reason) => LinkedInvoiceDelivery(
    at,
    businessId: businessId,
    business: business,
    became: became,
    refusedOn: refusedOn,
    refusedReason: reason,
  );
}

/// The confirmed links by which something made out to one customer can go, and the business whose link has [ended], which
/// alone could have it; empty while none has.
typedef LinkedWays = ({List<BillingPartyLink> to, String ended});

/// The ways of an invoice of [customer], given the [links] by customer: every link of that customer. A credit note of the
/// invoice [credits] goes where the [deliveries] say that invoice is, and nowhere else.
LinkedWays linkedWaysOf(
  String customer, {
  required Map<String, List<BillingPartyLink>> links,
  required Map<String, LinkedInvoiceDelivery> deliveries,
  String? credits,
}) {
  final linked = links[customer] ?? const <BillingPartyLink>[];
  final first = deliveries[credits];
  // a server that does not name the business decides by itself, with the one link there is
  if (first == null || first.business.isEmpty) return (to: linked, ended: '');
  final to = [
    for (final l in linked)
      if (l.targetWorkspaceId == first.businessId) l,
  ];
  return (to: to, ended: to.isEmpty ? first.business : '');
}

/// Where an issued invoice of a linked customer stands with the business that customer is.
enum LinkedStanding {
  /// The other business has it.
  delivered,

  /// Issued since the link was confirmed, and not delivered: it is sent again from the invoice.
  notDelivered,

  /// Issued before the link was confirmed: it goes nowhere by itself, and can be sent by hand.
  older,

  /// A credit note whose invoice is at a business that is linked no more: it goes nowhere.
  ended,
}

/// Where [invoice] stands with the business its customer is, given the [links] by customer and the [deliveries]; [dayOf] is
/// the calendar day of the seller. Null for a customer without a link, for a draft, and for an invoice that is cancelled or
/// went into another one.
LinkedStanding? linkedStandingOf(
  Invoice invoice, {
  required Map<String, List<BillingPartyLink>> links,
  required Map<String, LinkedInvoiceDelivery> deliveries,
  required DateTime Function(DateTime) dayOf,
}) {
  if (invoice.number.isEmpty || invoice.isVoided) return null;
  final own = deliveries[invoice.id];
  // where it went is known by name also when the link has ended since
  if (own != null && own.business.isNotEmpty) return LinkedStanding.delivered;
  final ways = linkedWaysOf(invoice.memberId, links: links, deliveries: deliveries, credits: invoice.creditOfInvoiceId);
  if (ways.ended.isNotEmpty) return LinkedStanding.ended;
  if (ways.to.isEmpty) return null;
  if (own != null) return LinkedStanding.delivered;
  if (invoice.isFolded) return null;
  final day = dayOf(invoice.issuedAt);
  final since = ways.to.any((l) => l.decidedAt != null && !day.isBefore(dayOf(l.decidedAt!)));
  return since ? LinkedStanding.notDelivered : LinkedStanding.older;
}

/// Delivers the seller's issued invoices to linked businesses, and says which were delivered.
abstract interface class LinkedInvoiceRepository {
  /// Delivers the invoice [invoiceId] once under [requestId] to the business [businessId]; asked again for the same invoice
  /// it is delivered already. [ofSeveral] says that the customer is linked with others too: a server that takes no choice
  /// is not asked then.
  Future<LinkedAnswer> deliver(String invoiceId, String requestId, {String? businessId, bool ofSeveral = false});

  /// The first delivery of each delivered invoice of [workspaceId]; null on a server that knows no deliveries.
  Future<Map<String, LinkedInvoiceDelivery>?> deliveriesOf(String workspaceId);
}

/// The confirmed links among [links], by the customer they belong to, each customer's in the order of the businesses' names.
Map<String, List<BillingPartyLink>> confirmedLinks(Iterable<BillingPartyLink> links) {
  final of = <String, List<BillingPartyLink>>{};
  for (final l in links) {
    if (l.state == BillingPartyLinkState.confirmed) (of[l.subjectId] ??= []).add(l);
  }
  for (final several in of.values) {
    several.sort((a, b) => compareNames(a.business, b.business));
  }
  return of;
}
