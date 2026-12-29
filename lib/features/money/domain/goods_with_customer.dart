// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The goods an invoice brought to its customer and that are still there: what the cancellation of the invoice asks about,
// and what a customer keeps of cancelled invoices, "delivered, not invoiced".

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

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

/// How many lines were said to be back and how many still with the customer, in the [payload] of a cancellation that waits
/// for approval; none where nobody was asked.
({int back, int out}) goodsAnswered(Map<String, Object?> payload) {
  final said = [
    for (final line in JsonReader.of(payload, context: 'invoice_void').listOrAbsent('goods'))
      JsonReader.of(line, context: 'invoice_void.goods').string('goods'),
  ];
  int lines(GoodsWhere where) => said.where((s) => s == where.wire).length;
  return (back: lines(GoodsWhere.back), out: lines(GoodsWhere.out));
}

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
