// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The files of the Demo: the examples a visitor takes, and the one the practice brought before the visit.
import 'dart:ui' show Locale;

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;

import '../../../l10n/app_localizations.dart';
import '../../l10n/context_l10n.dart';
import '../data/demo_take_on_domain.dart';
import 'demo_practice_seed.dart' show demoPracticeCountry;

/// The suppliers the practice took over from its old system, by the number they had there.
/// Number 1 is the linked business Kessler Conseil, which the practice had before.
const demoPracticeSuppliers = <String, Supplier>{
  'L-101': Supplier(
    id: 'demo-practice-supplier-1',
    number: '2',
    name: 'Papierhaus Lohwinkel',
    contact: 'Jette Lohwinkel', //
    street: 'Ahornsteig 6',
    postalCode: '10437',
    city: 'Berlin',
    countryCode: demoPracticeCountry,
  ),
  'L-102': Supplier(
    id: 'demo-practice-supplier-2',
    number: '3',
    name: 'Büroservice Tannengrund',
    contact: 'Arno Tannengrund', //
    street: 'Am Speicher 14',
    postalCode: '10243',
    city: 'Berlin',
    countryCode: demoPracticeCountry,
  ),
  'L-103': Supplier(
    id: 'demo-practice-supplier-3',
    number: '4',
    name: 'Druckerei Morgenrot',
    contact: 'Selma Morgenrot', //
    street: 'Setzergasse 3',
    postalCode: '14467',
    city: 'Potsdam',
    countryCode: demoPracticeCountry,
  ),
};

/// Puts the file with the suppliers of the practice among those [workspaceId] brought: five days before [visit]. Its
/// last line names a supplier a second time and is refused.
void standDemoPracticeFile(InMemoryTakeOnRepository files, String workspaceId, DateTime visit) => files.stand(
  workspaceId,
  TakeOnFile(
    kind: TakeOnKind.suppliers,
    name: 'Lieferanten.xlsx',
    sha256: '5e1f' * 16,
    lines: [
      for (final (i, key) in [...demoPracticeSuppliers.keys, demoPracticeSuppliers.keys.first].indexed)
        TakeOnLine(i + 2, _lineOf(key, demoPracticeSuppliers[key]!)),
    ],
  ),
  broughtAt: DateTime(visit.year, visit.month, visit.day - 5, visit.hour, visit.minute),
  made: {for (final MapEntry(:key, :value) in demoPracticeSuppliers.entries) key: value.id},
);

/// The line of a file that brings [supplier] under [key].
Map<String, String> _lineOf(String key, Supplier supplier) => {
  'key': key,
  'name': supplier.name,
  'contact': supplier.contact,
  'street': supplier.street,
  'postal_code': supplier.postalCode,
  'city': supplier.city,
  'country_code': supplier.countryCode,
};

/// The columns of the example tables, in the order the texts name them.
const _columns = {
  TakeOnKind.customers: [
    'key', 'company', 'first_name', 'last_name', 'street', 'postal_code', 'city', 'country_code', //
  ],
  TakeOnKind.suppliers: ['key', 'name', 'contact', 'street', 'postal_code', 'city', 'country_code'],
  TakeOnKind.items: ['key', 'name', 'price', 'barcode', 'home_place'],
};

/// The example of [kind] in [language], English for one that is not loaded. The lines of stock name the first of the
/// [items] a file brought; before any, goods of the Demo's shop by their barcodes, in places that hold none of them.
List<Map<String, String>> demoTakeOnExample(TakeOnKind kind, String language, {required List<String> items}) {
  final l10n = loadedAppLocalizations(Locale(language)) ?? englishL10n;
  return switch (kind) {
    TakeOnKind.customers => _table(kind, l10n.demoTakeOnCustomers),
    TakeOnKind.suppliers => _table(kind, l10n.demoTakeOnSuppliers),
    TakeOnKind.items => [
      for (final line in _table(kind, l10n.demoTakeOnItems)) {...line, 'unit': 'piece'},
    ],
    TakeOnKind.stock => _shelves(items),
  };
}

List<Map<String, String>> _table(TakeOnKind kind, String text) => [
  for (final line in text.split('\n'))
    {
      for (final (i, cell) in line.split(';').indexed)
        if (cell.isNotEmpty) _columns[kind]![i]: cell,
    },
];

/// Four openings, and one of an item nobody knows.
List<Map<String, String>> _shelves(List<String> items) {
  const amounts = [('14', '22'), ('6', '19.50'), ('20', '3.20'), ('8', '9')];
  final goods = items.isEmpty
      ? const [('4006381333931', 'DEPOT'), ('4006381333931', 'BRANCH'), ('MUG-001', 'BRANCH'), ('MUG-001', 'SHELF-A')]
      : [for (final item in items.take(amounts.length)) (item, 'MAIN')];
  return [
    for (final (i, (item, place)) in goods.indexed)
      {'item': item, 'place': place, 'quantity': amounts[i].$1, 'unit_cost': amounts[i].$2},
    const {'item': '9999', 'place': 'MAIN', 'quantity': '5', 'unit_cost': '12'},
  ];
}
