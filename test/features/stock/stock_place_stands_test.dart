// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a storage place stands, in its editor: a place of the plan is chosen, a whole site only for a place inside no other, the
// place around it is said while it has none of its own, a place of the plan with the same name is offered and never linked by
// itself, and a link to a place that is not open to the reader is said without a name and kept by every save.
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/core/places/plan_places_provider.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_drafts.dart';
import 'package:deskilo/features/stock/presentation/stock_place_editor.dart';
import 'package:deskilo/features/stock/presentation/stock_place_stands_field.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/plan_places.dart';

final _en = AppLocalizationsEn();
Finder _key(String key) => find.byKey(ValueKey(key));

/// [text] in the field of where the place stands; other fields of the form may say the same.
Finder _inField(String text) => find.descendant(of: find.byType(StockPlaceStandsField), matching: find.text(text));

/// The commands of the Demo, which keep what the editor sent.
class _Commands extends DemoStockConfigCommands {
  _Commands(super.workspaceId);

  final sent = <Map<String, Object?>>[];

  @override
  Future<StockSaved> savePlace(
    String workspaceId, {
    required StockPlaceDraft place,
    required String requestId,
    String? placeId,
    int? expectedRevision,
  }) {
    sent.add(place.toJson());
    return super.savePlace(workspaceId, place: place, requestId: requestId, placeId: placeId, expectedRevision: expectedRevision);
  }
}

/// A storage place of the tests.
StockPlaceConfig _place(String id, String kind, String name, {String? parent, StockPlaceStanding? standing}) => StockPlaceConfig(
  id: id,
  revision: 1,
  kind: kind,
  code: id.toUpperCase(),
  name: name,
  barcode: null,
  parentId: parent,
  active: true,
  virtual: false,
  standing: standing,
);

const _inStudio = StockPlaceStanding(place: studio, names: ['Harbour', 'Ground floor', 'Studio'], givenBy: 'shop');
const _hidden = StockPlaceStanding(place: null, names: [], givenBy: 'niche');

/// Opens the editor of [place] on a phone of [width] px over [plan], or the plan of one site.
Future<_Commands> _open(
  WidgetTester tester,
  StockPlaceConfig? place,
  List<StockPlaceConfig> all, {
  PlanPlaces? plan,
  double width = 390,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final commands = _Commands('ws-9')..plan = (() => plan ?? oneSite);
  for (final p in all) {
    commands.placeMap[p.id] = p;
  }
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [planPlacesProvider.overrideWith((ref) async => plan ?? oneSite)],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showStockPlaceEditor(context, commands, workspaceId: 'ws-9', place: place, all: all),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return commands;
}

/// Taps what has the key [key], wherever the form has scrolled to.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a place inside another stands in a room, and is offered no site', (tester) async {
    final shelf = _place('shelf', 'zone', 'Cupboard', parent: 'shop');
    final commands = await _open(tester, shelf, [_place('shop', 'warehouse', 'Shop'), shelf]);
    expect(_inField(_en.stockPlaceStandsNone), findsOneWidget);
    await _tap(tester, 'stock-place-stands');
    await _tap(tester, 'stock-place-stands-office-o-studio');
    expect(find.text('Ground floor › Studio'), findsOneWidget);
    await _tap(tester, 'stock-place-save');
    expect((commands.sent.single['stands_kind'], commands.sent.single['stands_id']), ('office', 'o-studio'));
    final kept = (await commands.places('ws-9')).singleWhere((p) => p.id == 'shelf');
    expect(kept.ownStanding?.path, 'Harbour › Ground floor › Studio');
  });

  testWidgets('a place on its own may stand at a whole site, and gives it up when it is put into another', (tester) async {
    final commands = await _open(tester, null, [_place('shop', 'warehouse', 'Shop')]);
    await tester.enterText(_key('stock-place-code'), 'NEW');
    await _tap(tester, 'stock-place-stands');
    await _tap(tester, 'stock-place-stands-site-s-harbour');
    await _tap(tester, 'stock-place-save');
    expect((commands.sent.single['stands_kind'], commands.sent.single['stands_id']), ('site', 's-harbour'));
  });

  testWidgets('without a link of its own the form says where the place around it stands', (tester) async {
    final shop = _place('shop', 'warehouse', 'Shop', standing: _inStudio);
    final shelf = _place('shelf', 'zone', 'Cupboard', parent: 'shop', standing: _inStudio);
    await _open(tester, shelf, [shop, shelf]);
    expect(find.text(_en.stockPlaceStandsTaken('Harbour › Ground floor › Studio')), findsOneWidget);
    await _tap(tester, 'stock-place-stands');
    await _tap(tester, 'stock-place-stands-level-l-first');
    expect(_key('stock-place-stands-taken'), findsNothing);
  });

  testWidgets('the place of the plan with the same name is offered, and linked by a tap only', (tester) async {
    final shop = _place('shop', 'warehouse', 'Shop');
    final shelf = _place('shelf', 'zone', 'Cupboard', parent: 'shop');
    final commands = await _open(tester, shelf, [shop, shelf]);
    expect(_key('stock-place-stands-suggest'), findsNothing);
    await tester.enterText(_key('stock-place-name'), 'salle lumiere');
    await tester.pumpAndSettle();
    expect(find.text(_en.stockPlaceStandsSuggest('Ground floor › Salle Lumière')), findsOneWidget);
    expect(_inField(_en.stockPlaceStandsNone), findsOneWidget, reason: 'nothing is linked by itself');
    await _tap(tester, 'stock-place-stands-suggest');
    expect(_key('stock-place-stands-suggest'), findsNothing);
    await _tap(tester, 'stock-place-save');
    expect(commands.sent.single['stands_id'], 'o-lumiere');
  });

  testWidgets('a hidden link is said without a name, and a save of another field leaves it alone', (tester) async {
    final shop = _place('shop', 'warehouse', 'Shop');
    final niche = _place('niche', 'zone', 'Niche', parent: 'shop', standing: _hidden);
    final commands = await _open(tester, niche, [shop, niche]);
    expect(find.text(_en.stockPlaceStandsHidden), findsOneWidget);
    expect(_inField(_en.stockPlaceStandsNone), findsNothing);
    await tester.enterText(_key('stock-place-name'), 'Studio');
    await tester.pumpAndSettle();
    expect(_key('stock-place-stands-suggest'), findsNothing, reason: 'it stands somewhere already');
    await _tap(tester, 'stock-place-save');
    expect(commands.sent.single.keys.where((k) => k.startsWith('stands')), isEmpty);
  });

  testWidgets('another place may be chosen instead of a hidden one', (tester) async {
    final shop = _place('shop', 'warehouse', 'Shop');
    final niche = _place('niche', 'zone', 'Niche', parent: 'shop', standing: _hidden);
    final commands = await _open(tester, niche, [shop, niche]);
    await _tap(tester, 'stock-place-stands');
    await _tap(tester, 'stock-place-stands-level-l-first');
    await _tap(tester, 'stock-place-save');
    expect(commands.sent.single['stands_id'], 'l-first');
  });

  testWidgets('the links are read whole at 320 px and text of twice the size', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final shop = _place('shop', 'warehouse', 'Shop', standing: _inStudio);
    final shelf = _place('shelf', 'zone', 'Salle Lumière', parent: 'shop', standing: _inStudio);
    await _open(tester, shelf, [shop, shelf], width: 320);
    await tester.ensureVisible(_key('stock-place-stands-suggest'));
    await tester.pumpAndSettle();
    expect(find.text(_en.stockPlaceStandsTaken('Harbour › Ground floor › Studio')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a business without a plan is not asked', (tester) async {
    await _open(tester, null, const [], plan: PlanPlaces(const []));
    expect(find.text(_en.stockPlaceStands), findsNothing);
    expect(_key('stock-place-save'), findsOneWidget);
  });

  test('a link is refused as the server refuses it, and one that stays is not', () async {
    var plan = oneSite;
    final commands = DemoStockConfigCommands('ws-9')..plan = (() => plan);
    var n = 0;
    Future<StockSaved> save(String? id, {String? parent, required ({PlaceRef? place})? stands, int? revision}) => commands.savePlace(
      'ws-9',
      place: StockPlaceDraft(
        kind: parent == null ? 'warehouse' : 'zone', code: 'C${n++}', name: 'C', active: true, receivesFromSuppliers: true,
        parentId: parent, stands: stands),
      requestId: 'r-$n',
      placeId: id,
      expectedRevision: revision,
    );
    Matcher refusedFor(StockRefusal reason) => throwsA(isA<StockConfigRefused>().having((e) => e.reason, 'reason', reason));

    final root = await save(null, stands: (place: harbour));
    expect(() => save(null, parent: root.id, stands: (place: harbour)), refusedFor(StockRefusal.standsSiteInside));
    expect(() => save(null, stands: (place: (kind: 'office', id: 'gone'))), refusedFor(StockRefusal.standsUnknown));
    final inner = await save(null, parent: root.id, stands: null);
    StockPlaceStanding? standing(List<StockPlaceConfig> all) => all.singleWhere((p) => p.id == inner.id).standing;
    expect(standing(await commands.places('ws-9'))?.givenBy, root.id, reason: 'it takes the site of the place around it');
    await save(inner.id, parent: root.id, stands: (place: studio), revision: inner.revision);
    expect(standing(await commands.places('ws-9'))?.givenBy, inner.id, reason: 'its own link comes first');
    plan = PlanPlaces(oneSite.all.where((p) => p.kind == PlaceKind.site));
    expect(standing(await commands.places('ws-9'))?.givenBy, root.id, reason: 'a link goes with its room');
  });

  test('the answer of the server is read, a hidden place without its name', () {
    final named = StockPlaceStanding.fromJson(const {
      'place_id': 'a', 'given_by': 'b', 'kind': 'office', 'id': 'o', 'names': ['Quai', 'Studio'],
    });
    expect((named.place, named.path, named.givenBy), ((kind: 'office', id: 'o'), 'Quai › Studio', 'b'));
    final hidden = StockPlaceStanding.fromJson(const {'place_id': 'a', 'given_by': 'a', 'hidden': true});
    expect((hidden.place, hidden.path), (null, ''));
  });
}
