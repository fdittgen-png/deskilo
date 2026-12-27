// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server that delivers invoices to linked businesses, and the links and invoices its tests stand on.
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

export 'package:deskilo/features/money/domain/linked_invoice_delivery.dart';
export 'package:deskilo/features/money/providers/linked_invoice_providers.dart';

/// The server: what it answers for each invoice, what it was asked, and what it delivered.
class LinkedServer implements LinkedInvoiceRepository {
  /// The answers to come for each invoice, a state, a whole answer or an error; without one it is delivered.
  final Map<String, List<Object>> answers = {};
  final List<(String, String)> asked = [];

  /// The business each delivery was asked for, and whether the customer is linked with others too.
  final List<({String? to, bool ofSeveral})> sentTo = [];
  final Map<String, LinkedInvoiceDelivery> delivered = {};

  /// Whether it is one that knows no deliveries.
  bool older = false;

  @override
  Future<LinkedAnswer> deliver(String invoiceId, String requestId, {String? businessId, bool ofSeveral = false}) async {
    asked.add((invoiceId, requestId));
    sentTo.add((to: businessId, ofSeveral: ofSeveral));
    final next = answers[invoiceId];
    final answer = next == null || next.isEmpty ? LinkedDeliveryState.delivered : next.removeAt(0);
    if (answer is LinkedAnswer) return answer;
    if (answer is! LinkedDeliveryState) throw answer as StateError;
    if (answer == LinkedDeliveryState.delivered) delivered[invoiceId] = deliveredTo((businessId ?? '').replaceFirst('w-', ''));
    return (state: answer, business: '');
  }

  @override
  Future<Map<String, LinkedInvoiceDelivery>?> deliveriesOf(String workspaceId) async => older ? null : {...delivered};
}

/// The delivery of an invoice to [business] on the twentieth of December, as the link of [linkTo] names it.
LinkedInvoiceDelivery deliveredTo(String business) =>
    LinkedInvoiceDelivery(DateTime.utc(2026, 12, 20, 12), businessId: 'w-$business', business: business);

/// A link of the customer [memberId] to [business], confirmed on the tenth of December unless it stands otherwise.
BillingPartyLink linkTo(
  String memberId,
  String business, {
  BillingPartyLinkState state = BillingPartyLinkState.confirmed,
}) => BillingPartyLink(
  id: 'link-$memberId-$business',
  subjectId: memberId,
  targetWorkspaceId: 'w-$business',
  state: state,
  requestedAt: DateTime.utc(2026, 12),
  decidedAt: state == BillingPartyLinkState.confirmed ? DateTime.utc(2026, 12, 10, 12) : null,
  business: business,
);

/// An invoice of 12.00 to [memberId] with one line that can be credited, issued on [issuedAt].
Invoice soldTo(
  String memberId, {
  String id = 'inv-1',
  String? number,
  DateTime? issuedAt,
  DateTime? voidedAt,
  String? credits,
}) => Invoice(
  id: id,
  creditOfInvoiceId: credits,
  workspaceId: 'ws-1',
  memberId: memberId,
  number: number ?? 'F-$id',
  issuedAt: issuedAt ?? DateTime.utc(2026, 12, 15, 12),
  voidedAt: voidedAt,
  title: 'Sale',
  lines: [
    invoiceLineFromSnapshot(const {
      'kind': 'service',
      'label': 'Advice',
      'amount_cents': 1200,
      'vat_percent': 0,
      'vat_category': 'S',
      'commercial': {
        'version': 1,
        'line_id': 'l-1',
        'quantity': '1',
        'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
        'unit_price': {'amount': '12', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
        'supply': 'general',
        'tax_facts': <String, Object?>{},
        'amounts': {
          'currency': 'EUR',
          'net_minor': '1200',
          'tax_minor': '0',
          'gross_minor': '1200',
          'rule': 'half_up_per_line',
        },
      },
    }),
  ],
  totalCents: 1200,
  currency: 'EUR',
  memberName: 'Agence Numa',
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Owner',
  signature: 'sig',
  source: 'standalone',
);
