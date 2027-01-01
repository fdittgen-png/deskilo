// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A quantity of the stock is said in one place. `stockQuantityWithUnit` only puts a number and a unit side by side ("6
// piece"); `stockQuantityText` (lib/core/i18n/stock_quantity_text.dart, where the low-stock notice reads it too) knows the plural of a piece in the reader's language and is the only one that may use it. The ceiling is that one file.
//
// A message takes a quantity with its unit as one argument. A message that sets a unit of its own behind a number
// ("{quantity} {unit}") says "36 piece" in every language, so none does, except the two the shared texts are made of and
// the settings, whose unit arrives in the number of its value.
import 'dart:convert';
import 'dart:io';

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

/// The messages that join a number and a unit: the shared texts, and the settings.
const _joining = {'stockQuantityWithUnit', 'purchaseOrderQuantityInUnit', 'settingFloorNote', 'settingMaxOnly', 'settingMinOnly', 'settingRange', 'settingValueWithUnit', 'settingVersionLine'};

final _unitBehind = RegExp(r'\}[ \u00a0\u202f]\{unit\}');

/// The messages of [arb] that set a unit behind a number and may not.
Set<String> messagesWithBareUnit(Map<String, dynamic> arb) => {
  for (final MapEntry(:key, :value) in arb.entries)
    if (value is String && !_joining.contains(key) && _unitBehind.hasMatch(value)) key,
};

void main() {
  test('no message sets a unit behind a number of its own', () {
    expect(messagesWithBareUnit({'a': '{quantity} {unit} on hand', 'b': '{quantity} on hand', 'settingRange': 'Between {min} and {max} {unit}'}), {'a'});
    for (final language in ['en', 'de', 'fr', 'es', 'it']) {
      final arb = jsonDecode(File('lib/l10n/app_$language.arb').readAsStringSync()) as Map<String, dynamic>;
      expect(messagesWithBareUnit(arb), isEmpty, reason: '$language: pass stockQuantityText or quantityTextInUnit as the quantity');
      expect(_joining.difference(arb.keys.toSet()), isEmpty, reason: 'a message that is gone leaves the list');
    }
  });

  test('the guard sees a bare quantity outside its home, and leaves the home alone', () {
    expect(bareQuantityFiles({'a.dart': "l10n.stockQuantityWithUnit('6', 'piece')"}), {'a.dart'});
    expect(bareQuantityFiles({_home: "l10n.stockQuantityWithUnit('6', 'kg')"}), isEmpty);
  });

  test('every quantity with its unit is said by stockQuantityText', () {
    final files = {for (final f in appAndPackageFiles()) if (!f.path.contains('/l10n/')) f.path.replaceAll(r'\', '/'): f.readAsStringSync()};
    expect(files.keys, contains(_home), reason: 'the guard reads the sources');
    expect(bareQuantityFiles(files), isEmpty, reason: 'use stockQuantityShown (stock_place_text.dart) or stockQuantityText');
  });
}
