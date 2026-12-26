// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The codes Atelier Lumi has for the goods it orders: the ones its orders name, one it no longer uses, and one that
// fits two articles.
import '../data/demo_orders_domain.dart';
import '../demo_names.dart';

/// The code [code] of Atelier Lumi, of the kind [kind], for [article] in the package unit [unit]; with [perUnit] its
/// deliveries ask for a code on each unit.
CustomerItemCode _lumi(
  String code,
  CodeArticle article,
  CustomerCodeKind kind, {
  String? unit,
  bool? preferred,
  bool perUnit = false,
}) =>
    CustomerItemCode(
      id: 'demo-customer-code-$code-${kind.name}',
      customerId: 'demo-customer-lumi',
      customerName: 'Atelier Lumi',
      article: article,
      unit: unit,
      code: code,
      kind: kind,
      preferred: preferred ?? false,
      perUnit: perUnit,
      // null: it says neither, as a code that is no longer used
      active: preferred != null,
      revision: 1,
    );

/// The codes the reference business keeps for its customers.
List<CustomerItemCode> seedDemoCustomerCodes() {
  final beans = CodeArticle(id: 'demo-item-beans', name: DemoNames.of(DemoName.coffeeBeans), unit: 'kg');
  final mugs = CodeArticle(id: 'demo-item-mugs', name: DemoNames.of(DemoName.mugs), unit: 'piece');
  return [
    _lumi('LUMI-CAFE-01', beans, CustomerCodeKind.reference, preferred: true),
    _lumi('LUMI-MUG', mugs, CustomerCodeKind.reference, preferred: true, perUnit: true),
    _lumi('LUMI-MUG-6', mugs, CustomerCodeKind.barcode, unit: 'box', preferred: true),
    _lumi('LUMI-2024-MUG', mugs, CustomerCodeKind.reference),
    _lumi('LUMI-GIFT', mugs, CustomerCodeKind.reference, preferred: false),
    _lumi('LUMI-GIFT', beans, CustomerCodeKind.barcode, preferred: false),
  ];
}
