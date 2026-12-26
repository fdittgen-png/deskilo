// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The check of a file of items says before anything is written how many lines have no price and so come in as not for
// sale, with up to three names; a typed 0 is a price. Nothing is said of a file where every item has one.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:deskilo/features/take_on/data/in_memory_take_on_repository.dart';
import 'package:deskilo/features/take_on/domain/take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;
import 'take_on_wire.dart';

const _ws = 'ws-1';

/// A file of items named by its lines, each with the price it has in the file.
TakeOnFile _items(List<(String, String)> lines) => TakeOnFile(
  kind: TakeOnKind.items,
  name: 'items.csv',
  sha256: 'i' * 64,
  lines: [
    for (final (i, (name, price)) in lines.indexed) TakeOnLine(i + 2, {'key': 'I$i', 'name': name, 'unit': 'piece', 'price': price}),
  ],
);

/// Five lines without a price, one free of charge and one with a price.
final _mixed = _items([
  ('Beans', ''), ('Flyer', '0'), ('Cups', ' '), ('Jam', '2.50'), ('Cloths', ''), ('Filter paper', ''), ('Lids', ''),
]);

/// The sentence as it stands on the page; null when nothing is said.
String? _said(WidgetTester tester) {
  final found = find.byKey(const ValueKey('take-on-not-for-sale'));
  return found.evaluate().isEmpty ? null : tester.widget<Text>(found).data;
}

/// Hands [file] over and opens its page.
Future<void> _open(WidgetTester tester, TakeOnFile file, {double width = 390, String locale = 'en'}) async {
  final server = InMemoryTakeOnRepository();
  final id = (await server.stage(_ws, file, requestId: 'r')).batchId;
  await pumpApp(
    tester,
    null,
    router: takeOnRouter(at: Routes.takeOnFile(id)),
    size: Size(width, 900),
    locale: Locale(locale),
    textScale: 1.3,
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
      takeOnRepositoryProvider.overrideWithValue(server),
      workspaceUnitListProvider(_ws).overrideWith((ref) async => builtInUnits),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadRealFonts);

  for (final (width, locale) in [(390.0, 'en'), (390.0, 'de'), (768.0, 'de'), (1440.0, 'de')]) {
    testWidgets('${width.round()} wide in $locale: the lines without a price are counted and three are named', (tester) async {
      final l = await AppLocalizations.delegate.load(Locale(locale));
      await _open(tester, _mixed, width: width, locale: locale);
      final said = _said(tester);
      expect(said, startsWith(l.takeOnNotForSale(5, '5', '|').split('|').first));
      expect(said, allOf(contains('Beans'), contains('Cups'), contains('Cloths'), contains('…')));
      expect(said, isNot(anyOf(contains('Flyer'), contains('Filter paper'))));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('one line is said as one, without an ellipsis', (tester) async {
    await _open(tester, _items([('Beans', ''), ('Jam', '2.50')]));
    expect(_said(tester), '1 line has no price: it comes in as not for sale (Beans).');
  });

  testWidgets('nothing is said where every item has a price, also a price of 0', (tester) async {
    await _open(tester, _items([('Flyer', '0'), ('Jam', '2.50')]));
    expect(find.byKey(const ValueKey('take-on-add')), findsWidgets, reason: 'the check is done');
    expect(_said(tester), isNull);
  });
}
