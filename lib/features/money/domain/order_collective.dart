// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The collective invoice that took an order's invoice: the money of both is asked and recorded there.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// The collective invoice an invoice was taken into, as far as the reader may know it.
@immutable
class OrderCollective {
  const OrderCollective({this.invoiceId, this.number, this.divided = true});

  /// Reads the `collective` of a payment or a deposit; null where the invoice stands alone, or a server does not say it.
  static OrderCollective? maybeFromJson(JsonReader? r) => r == null
      ? null
      : OrderCollective(
          invoiceId: r.stringOrNull('invoice_id'),
          number: r.stringOrNull('number'),
          divided: r.raw('divided') != false,
        );

  /// The collective invoice; null for a reader who may not open it.
  final String? invoiceId;

  /// Its number; null for a reader who may not open it.
  final String? number;

  /// Whether the amounts beside the state are known for the one invoice: a part payment is not divided among those in it.
  final bool divided;
}
