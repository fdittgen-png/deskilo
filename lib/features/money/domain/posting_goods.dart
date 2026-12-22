// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The goods among the lines of an invoice, as `posting_goods_part` reads them
// on the server: what a sale books apart from the services, where the book
// has an account for goods.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

/// What goods come to on a document: their net and the tax on it.
typedef GoodsPart = ({int net, int vat});

/// No goods at all: the whole amount is services.
const GoodsPart noGoods = (net: 0, vat: 0);

/// The goods of [invoice] taxed as [total], or all of them on a document that
/// states no tax. The amounts are the ones frozen on each line, which the
/// document's totals are the sum of.
GoodsPart goodsPartOf(Invoice invoice, [InvoiceVatTotal? total]) {
  var net = 0;
  var vat = 0;
  for (final line in invoice.lines) {
    if (line.commercial case CommercialLineV1(supply: CommercialSupply.goods, :final amounts)
        when total == null ||
            (line.vatPercent == total.percent && _category(line.vatCategory) == _category(total.category))) {
      net += total == null ? amounts.grossMinor : amounts.netMinor;
      vat += total == null ? 0 : amounts.taxMinor;
    }
  }
  return (net: net, vat: vat);
}

/// A document issued before categories were frozen is a standard sale.
String _category(String category) => category.isEmpty ? 'S' : category;
