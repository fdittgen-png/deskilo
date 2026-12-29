// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The goods an invoice brought to its customer and that are still there: what the cancellation of the invoice asks about,
// and what a customer keeps of cancelled invoices, "delivered, not invoiced".

/// Where the goods of an invoice line are when the invoice is cancelled.
enum GoodsWhere {
  /// They are at the business again and go back to the place they left.
  back('back'),

  /// The customer keeps them: they stay out and are listed at the customer.
  out('out');

  const GoodsWhere(this.wire);

  /// The word the server reads.
  final String wire;
}

/// What a person answered for each line that is out, by the id of the line.
typedef GoodsAnswers = Map<String, GoodsWhere>;

/// The goods of one line of an invoice that are with the customer.
class GoodsWithCustomer {
  const GoodsWithCustomer({
    required this.invoiceId,
    required this.number,
    required this.lineId,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.onDelivery,
    required this.since,
    required this.movements,
  });

  final String invoiceId;

  /// The number of that invoice.
  final String number;
  final String lineId;
  final String name;

  /// How much is out, as exact decimal text in the [unit] of the line.
  final String quantity;
  final String unit;

  /// Whether they left on a delivery of their own, and not with the invoice.
  final bool onDelivery;

  /// When the first of them left; null where the server did not say.
  final DateTime? since;

  /// The movements that brought them there: what a return takes back.
  final List<String> movements;

  /// The answer chosen before the person says anything: goods that left with the invoice itself come back with it, for that
  /// is a mistake at the desk; of a delivery nobody can know, so nothing is chosen.
  GoodsWhere? get presumed => onDelivery ? null : GoodsWhere.back;
}

/// Reads what is with a customer and drafts the invoice that asks for it again.
abstract interface class GoodsWithCustomerPort {
  /// What of [invoiceId] is with its customer; null where the server does not know the question yet.
  Future<List<GoodsWithCustomer>?> ofInvoice(String workspaceId, String invoiceId);

  /// What [memberId] keeps of cancelled invoices; null where the server does not know the question yet.
  Future<List<GoodsWithCustomer>?> ofCustomer(String workspaceId, String memberId);

  /// The draft that invoices the goods of the cancelled [invoiceId] again, as the invoice editor opens it.
  Future<Map<String, Object?>> draftAgain(String workspaceId, String invoiceId);
}
