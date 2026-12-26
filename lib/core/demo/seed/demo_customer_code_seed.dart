// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The codes Atelier Lumi has for the goods it orders: the ones its orders name, one it no longer uses, and one that fits
// two articles.
import '../data/demo_orders_domain.dart';
import '../demo_names.dart';

/// One code of Atelier Lumi for [item], counted in [unit].
CustomerItemCode _lumi(
  int number,
  String code, {
  required String item,
  required DemoName name,
  String unit = 'piece',
  String? packed,
  CustomerCodeKind kind = CustomerCodeKind.reference,
  bool preferred = false,
  bool active = true,
}) => CustomerItemCode(
  id: 'demo-customer-code-$number',
  customerId: 'demo-customer-lumi',
  customerName: 'Atelier Lumi',
  article: CodeArticle(id: item, name: DemoNames.of(name), unit: unit),
  unit: packed,
  code: code,
  kind: kind,
  preferred: preferred,
  active: active,
  revision: 1,
);

/// The codes the reference business keeps for its customers.
List<CustomerItemCode> seedDemoCustomerCodes() => [
  _lumi(1, 'LUMI-CAFE-01', item: 'demo-item-beans', name: DemoName.coffeeBeans, unit: 'kg', preferred: true),
  _lumi(2, 'LUMI-MUG', item: 'demo-item-mugs', name: DemoName.mugs, preferred: true),
  _lumi(3, 'LUMI-MUG-6', item: 'demo-item-mugs', name: DemoName.mugs, packed: 'box', kind: CustomerCodeKind.barcode, preferred: true),
  _lumi(4, 'LUMI-2024-MUG', item: 'demo-item-mugs', name: DemoName.mugs, active: false),
  _lumi(5, 'LUMI-GIFT', item: 'demo-item-mugs', name: DemoName.mugs),
  _lumi(6, 'LUMI-GIFT', item: 'demo-item-beans', name: DemoName.coffeeBeans, unit: 'kg', kind: CustomerCodeKind.barcode),
];
