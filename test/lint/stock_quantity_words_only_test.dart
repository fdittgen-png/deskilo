// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A quantity of the stock is said in one place. `stockQuantityWithUnit` only puts a number and a unit side by side ("6
// piece"); `stockQuantityText` (lib/core/i18n/stock_quantity_text.dart, where the low-stock notice reads it too) knows the plural of a piece in the reader's language and is the only one that may use it. The ceiling is that one file.
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The one file that may put a number and a unit side by side.
const _home = 'lib/core/i18n/stock_quantity_text.dart';

final _bare = RegExp(r'\bstockQuantityWithUnit\b');

/// The files of [files] (path to source) that use the bare text outside its home.
Set<String> bareQuantityFiles(Map<String, String> files) => {
  for (final e in files.entries)
    if (e.key != _home && _bare.hasMatch(e.value)) e.key,
};

void main() {
  test('the guard sees a bare quantity outside its home, and leaves the home alone', () {
    expect(bareQuantityFiles({'a.dart': "l10n.stockQuantityWithUnit('6', 'piece')"}), {'a.dart'});
    expect(bareQuantityFiles({_home: "l10n.stockQuantityWithUnit('6', 'kg')"}), isEmpty);
  });

  test('every quantity with its unit is said by stockQuantityText', () {
    final files = {for (final f in handWrittenDartFiles('lib')) if (!f.path.contains('/l10n/')) f.path.replaceAll(r'\', '/'): f.readAsStringSync()};
    expect(files.keys, contains(_home), reason: 'the guard reads the sources');
    expect(bareQuantityFiles(files), isEmpty, reason: 'use stockQuantityShown (stock_place_text.dart) or stockQuantityText');
  });
}
