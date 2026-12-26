// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The header store of an order revision: the fields of an order's header that
// are keys of one object on the server rather than columns. A later field is
// one more key here and one more key the server's cleaner knows.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'customer_contact.dart';
import 'customer_order_type.dart';
import 'document_charge.dart';
import 'document_handover.dart';
import 'order_discount.dart';
import 'payment_method.dart';
import 'sales_policy.dart';

/// The header store of an order revision: the fields of the order's header
/// that are keys of one object on the server rather than columns of their own.
/// It keeps every key it read, also one this app does not know yet, so an edit
/// sends back what it did not touch. A confirmed revision's header is frozen
/// with it; a key a revision does not carry reads as that field's default.
@immutable
class CustomerOrderHeader {
  const CustomerOrderHeader([this._values = const {}]);

  /// Reads the `header` of a revision; none (a server before the header store) is the empty header.
  factory CustomerOrderHeader.fromJson(Object? raw) =>
      CustomerOrderHeader({...JsonReader.orEmpty(raw, context: 'order header').json});

  final Map<String, Object?> _values;

  /// The header as `save_customer_order_draft_v1` takes it as `p_header`: every key held.
  Map<String, Object?> toWire() => {..._values};

  /// The kind of order this header names; none names a sales order.
  OrderType get type => OrderType.of(_values[OrderTypeKeys.type]);

  /// The order a return order takes goods back from, as this header names it.
  String? get returnsOrderId => switch (_values[OrderTypeKeys.returnsOrder]) {
    final String id => id,
    _ => null,
  };

  /// The header key of the order's currency, as the server names it (also in what it refuses).
  static const currencyKey = 'currency';

  /// The currency the header states, by its code; none: the server states the order's when the draft is saved.
  String? get currency => switch (_values[currencyKey]) { final String code => code, _ => null };

  /// This header stating [code] as the order's currency, as the server answered it after a save. The other keys stay.
  CustomerOrderHeader withCurrency(String code) => CustomerOrderHeader({..._values, currencyKey: code});

  /// The header key of how the order will be paid, as the server names it (also in what it refuses).
  static const paymentMethodKey = 'payment_method';

  /// How the order will be paid, as this header names it; none: no method is said (or one this app does not know).
  PaymentMethod? get paymentMethod => switch (_values[paymentMethodKey]) {
    final String wire => PaymentMethod.fromWire(wire),
    _ => null,
  };

  /// Whether this header names the method at all, a method or none: a new order whose first save names none takes
  /// its customer's usual method on the server.
  bool get statesPaymentMethod => _values.containsKey(paymentMethodKey);

  /// This header with [method] as how the order will be paid; null names "none", which the server reads as the
  /// method taken away (and, on a new order, as no customer's method either). The other keys stay.
  CustomerOrderHeader withPaymentMethod(PaymentMethod? method) =>
      CustomerOrderHeader({..._values, paymentMethodKey: method?.wireName});

  /// The header key of the person to talk to at the customer, as the server names it (also in what it refuses).
  static const contactKey = 'contact';

  /// The person the order names as its contact, as the copy the header holds; none: the order names nobody.
  OrderContact? get contact => OrderContact.fromJson(_values[contactKey]);

  /// This header naming [contact] as the order's contact; null names nobody, which the server reads as the contact
  /// taken away. The other keys stay.
  CustomerOrderHeader withContact(OrderContact? contact) =>
      CustomerOrderHeader({..._values, contactKey: contact?.toWire()});

  /// The header key of the discount on the whole order, as the server names it (also in what it refuses).
  static const discountKey = 'discount_percent';

  /// The discount as this header holds it, decimal text; empty when there is none. A text that is no discount is kept
  /// as typed, so the server refuses it instead of the order losing it.
  String get discountText => switch (_values[discountKey]) { null => '', final value => '$value' };

  /// The discount on the order in percent, as decimal text; null when there is none or the text is not one.
  String? get discountPercent => orderDiscountOf(discountText);

  /// [discountPercent] as a number, for the page and the print to write in the reader's format.
  num? get discountRate => num.tryParse(discountPercent ?? '');

  /// This header with the discount [text], decimal text as typed; empty names none, which the server reads as the
  /// discount taken away. The other keys stay.
  CustomerOrderHeader withDiscount(String text) => CustomerOrderHeader({
    ..._values,
    discountKey: text.isEmpty ? null : orderDiscountOf(text) ?? text,
  });

  /// What the order itself says of being delivered in parts, for its lines that say nothing of their own.
  SalesPolicies get policies => SalesPolicies.fromJson(_values[SalesPolicies.key]);

  /// This header with [policies]; none said is named as none, which the server reads as taken away. The other keys stay.
  CustomerOrderHeader withPolicies(SalesPolicies policies) =>
      CustomerOrderHeader({..._values, SalesPolicies.key: policies.toWire()});

  /// The codes of the charges somebody removed; null: the header does not say.
  List<String>? get chargesDeclined => DocumentCharge.declinedOf(_values[DocumentCharge.declinedKey]);

  /// This header with [codes] as the removed charges. The other keys stay.
  CustomerOrderHeader withChargesDeclined(List<String> codes) =>
      CustomerOrderHeader({..._values, DocumentCharge.declinedKey: codes});

  /// How the goods change hands and where they go.
  DocumentHandover get handover => DocumentHandover.of(_values);

  /// This header with [handover]. The other keys stay.
  CustomerOrderHeader withHandover(DocumentHandover handover) =>
      CustomerOrderHeader({..._values, ...handover.toWire()});

  /// The project a project order is for, as this header names it.
  String? get projectId => switch (_values[OrderTypeKeys.project]) {
    final String id => id,
    _ => null,
  };

  /// This header naming the order's kind whole: [type] with the order returned
  /// (a return order) or the project (a project order), and the other one
  /// named as none, so the server reads exactly this kind. The other keys stay.
  CustomerOrderHeader withKind(OrderType type, {String? returnsOrderId, String? projectId}) => CustomerOrderHeader({
    ..._values,
    OrderTypeKeys.type: type.wire,
    OrderTypeKeys.returnsOrder: type == OrderType.returnOrder ? returnsOrderId : null,
    OrderTypeKeys.project: type == OrderType.project ? projectId : null,
  });
}
