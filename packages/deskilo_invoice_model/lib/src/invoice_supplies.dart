// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an invoice bills: goods, services or both, read from its lines alone. Where a line does not say it, nothing is
// guessed. This is not the question when the tax falls due (`vat_goods_tax_point.dart`): a deposit asked for goods is
// not due at their delivery, but it is for goods.
import 'commercial_deposit.dart';
import 'commercial_line_snapshot.dart';
import 'invoice.dart';
import 'invoice_line_commercial.dart';

/// What the lines of an invoice supply, taken together.
enum InvoiceSupplies {
  /// Every line that supplies something supplies goods.
  goods,

  /// Every line that supplies something supplies a service.
  services,

  /// Some lines supply goods, the others services.
  both,

  /// A line does not say what it supplies, or no line supplies anything.
  unknown,
}

/// The kinds of a monthly line that are a service by what they are.
const _serviceKinds = {'subscription', 'overage', 'accessories', 'level', 'office', 'desk', 'package'};

/// The kinds of a line that is money and no supply.
const _moneyKinds = {'payment', 'expense'};

/// What one line of an invoice supplies.
extension InvoiceLineSupplies on InvoiceLine {
  /// The word the line carries for what it sells, whatever it is; null or empty where it carries none.
  Object? get _said => switch (commercial) {
    final CommercialLineV1 v1 => v1.sells,
    final CommercialLineUnsupported u => u.raw['sells'],
    null => sells,
  };

  /// What the line supplies: goods, services or not known; null for a line that does not count, because it is money or
  /// has no kind of its own.
  InvoiceSupplies? get supplies => _suppliesBeside(goods: true);

  /// The same for a line of an invoice whose charges can go with [goods], or cannot (`chargesFollowGoods`).
  InvoiceSupplies? _suppliesBeside({required bool goods}) {
    if (_moneyKinds.contains(kind)) return null;
    // a charge that is part of the price of goods is what they are, whatever it was typed as
    if (goods && chargeOfGoods) return InvoiceSupplies.goods;
    // what the line says of itself comes first
    if (_said case final word? when word != '') return _word(word);
    final part = deposit;
    if (part?.role != null) {
      return _word(part!.asksFor);
    }
    return switch (commercial) {
      final CommercialLineV1 v1 => _commercialSupplies(v1.supply.wire, v1.reservationChargeId),
      final CommercialLineUnsupported u => _commercialSupplies(u.raw['supply'], u.raw['reservation_charge_id']),
      // a rounding, a discount or a correction follows the lines beside it
      null when kind == 'adjustment' => null,
      null => _serviceKinds.contains(kind) ? InvoiceSupplies.services : InvoiceSupplies.unknown,
    };
  }
}

/// What the [word] of a line or of a deposit says; not known for any other word.
InvoiceSupplies _word(Object? word) => switch (word) {
  'goods' => InvoiceSupplies.goods,
  'service' => InvoiceSupplies.services,
  _ => InvoiceSupplies.unknown,
};

/// What a commercial line supplies by its frozen [supply] and the id of the [rental] it bills.
InvoiceSupplies _commercialSupplies(Object? supply, Object? rental) => switch (supply) {
  'goods' => InvoiceSupplies.goods,
  'property' => InvoiceSupplies.services,
  _ when rental is String && rental.trim().isNotEmpty => InvoiceSupplies.services,
  // 'general' too: the form of a free line fills that word in without asking, so it is no answer
  _ => InvoiceSupplies.unknown,
};

/// What an invoice bills.
extension InvoiceSuppliesOf on Invoice {
  /// Goods, services or both, by the lines that count; not known as soon as one of them does not say it, and without any.
  InvoiceSupplies get supplies {
    final goods = lines.chargesFollowGoods;
    final said = {for (final line in lines) ?line._suppliesBeside(goods: goods)};
    if (said.isEmpty || said.contains(InvoiceSupplies.unknown)) return InvoiceSupplies.unknown;
    return said.length == 1 ? said.single : InvoiceSupplies.both;
  }
}
