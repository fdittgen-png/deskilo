// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The goods a credit note brought back and that still lie here: what the cancellation of the credit note asks about. Its
// answers are words of their own, so that they are never sent for an invoice.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

// whoever reads the answers of a cancellation reads both kinds: an approval does not know which document it is about
export 'goods_with_customer.dart' show goodsAnswered;

/// Where the goods a credit note brought in are when the credit note is cancelled.
enum CreditGoodsWhere {
  /// They stay where they lie, and can go out again where [GoodsOfCreditNote.mayGoAgain] says so.
  here('here'),

  /// They left again: they are booked from their place back to the customer.
  gone('gone');

  const CreditGoodsWhere(this.wire);

  /// The word the server reads.
  final String wire;
}

/// What a person answered for each line whose goods lie here, by the id of the line of the credit note.
typedef CreditGoodsAnswers = Map<String, CreditGoodsWhere>;

/// How many lines were said to stay here and how many to have gone out again, in the [payload] of a cancellation that
/// waits for approval; none where nobody was asked.
({int here, int gone}) creditGoodsAnswered(Map<String, Object?> payload) {
  final said = [
    for (final line in JsonReader.of(payload, context: 'invoice_void').listOrAbsent('goods'))
      JsonReader.of(line, context: 'invoice_void.goods').string('goods'),
  ];
  int lines(CreditGoodsWhere where) => said.where((s) => s == where.wire).length;
  return (here: lines(CreditGoodsWhere.here), gone: lines(CreditGoodsWhere.gone));
}

/// The order that the cancellation of a credit note opened again, from the [payload] of the event that says so; null for
/// every other event.
({String orderId, String number})? orderOpenedAgain(Map<String, Object?> payload) =>
    switch (JsonReader.of(payload, context: 'invoice_void').objectOrNull('order_opened_again')) {
      final order? => (orderId: order.string('order_id'), number: order.string('number')),
      null => null,
    };

/// The goods of one line of a credit note that lie here.
class GoodsOfCreditNote {
  const GoodsOfCreditNote({
    required this.lineId,
    required this.name,
    required this.quantity,
    required this.unit,
    required this.place,
    required this.mayGoAgain,
    this.closedOrder,
  });

  final String lineId;
  final String name;

  /// How much lies here, as exact decimal text in the [unit] of the line.
  final String quantity;
  final String unit;

  /// The name of the place they lie at, of several places all names; empty where the server names none.
  final String place;

  /// Whether what stays here can be sent again on its delivery; otherwise it can only be credited anew.
  final bool mayGoAgain;

  /// The number of the closed order that opens again when these goods stay here; null where none does.
  final String? closedOrder;
}

/// Reads what a credit note brought in.
abstract interface class CreditNoteGoodsPort {
  /// What [creditNoteId] brought in and still lies here; null where the server does not know the question yet.
  Future<List<GoodsOfCreditNote>?> ofCreditNote(String workspaceId, String creditNoteId);
}
