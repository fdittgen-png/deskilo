// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4545 -- one picker and one rule for the unit of a line. In the money feature and the stock's receipts only the rule (`providers/line_unit_offer.dart`) reads the
// units providers, and only the picker (`widgets/line_unit_picker.dart`) draws a unit dropdown: a line that builds its own unit list is a
// line that offers a unit the server refuses at invoicing. The ceiling is the two files; nothing else may join them.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

const _rule = 'lib/features/money/providers/line_unit_offer.dart';
const _picker = 'lib/features/money/presentation/widgets/line_unit_picker.dart';

/// The files that name the providers and read nothing from them: the one that declares them, and the one that says which
/// reads to repeat after a supplier's article was saved.
const _declares = {
  'lib/features/money/providers/pickable_units_provider.dart',
  'lib/features/money/providers/realtime_invalidations.dart',
};

final _reads = RegExp(r'\b(pickableUnitsProvider|itemOrderUnitsProvider)\b');
/// The words a line's unit field carries: a dropdown labelled with one of them is a line's own unit list.
final _ownList = RegExp(
  r'(AppDropdownField|DropdownButton(FormField)?)<[^>]*>\s*\([^;]*?\blabel(Text)?:\s*(?:\w+\.)?(standaloneInvoiceLineUnit|purchaseOrderUnit|purchasesUnit)\b',
  dotAll: true,
);

/// The files of [files] that read a units provider where only the rule may.
Set<String> unitProviderReaders(Map<String, String> files) => {
  for (final e in files.entries)
    if (e.key != _rule && !_declares.contains(e.key) && _reads.hasMatch(e.value)) e.key,
};

/// The files of [files] that draw a unit dropdown of their own.
Set<String> ownUnitDropdowns(Map<String, String> files) => {
  for (final e in files.entries)
    if (e.key != _picker && _ownList.hasMatch(e.value)) e.key,
};

void main() {
  test('the guard reads a units provider outside the rule, and a unit dropdown outside the picker', () {
    expect(unitProviderReaders({'a.dart': 'ref.watch(pickableUnitsProvider(ws))'}), {'a.dart'});
    expect(unitProviderReaders({_rule: 'ref.watch(pickableUnitsProvider(ws))'}), isEmpty);
    expect(ownUnitDropdowns({'a.dart': 'DropdownButtonFormField<String>(items: [], decoration: InputDecoration(labelText: l.standaloneInvoiceLineUnit))'}), {'a.dart'});
    expect(ownUnitDropdowns({'a.dart': 'AppDropdownField<String>(label: l10n.purchaseOrderUnit, items: [])'}), {'a.dart'});
    expect(ownUnitDropdowns({'a.dart': 'DropdownButtonFormField<String>(items: [], decoration: InputDecoration(labelText: l.standaloneInvoiceLineCustomer))'}), isEmpty);
  });

  test('no line reads the units providers or draws a unit dropdown of its own', () {
    // the money feature, and the stock's receipts and put-away: the purchase side of the same rule
    final files = {
      for (final dir in ['lib/features/money', 'lib/features/stock'])
        for (final f in handWrittenDartFiles(dir)) f.path.replaceAll(r'\', '/'): f.readAsStringSync(),
    };
    expect(unitProviderReaders(files), isEmpty, reason: 'read the offer (lineUnitOfferProvider), never the units providers: one rule for every line');
    expect(ownUnitDropdowns(files), isEmpty, reason: 'a unit is picked with LineUnitPicker, never a dropdown of a line\'s own');
  });
}
