// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4819 -- the Demo's levels, places and tills are named in the language the
// visitor saw when the Demo was entered or reset, and keep that language until
// the next Reset; anything built without a language reads them in English.
import 'package:deskilo/core/demo/data/demo_money.dart' show demoStudioPasses;
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_ids.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/till/demo_drawer_rules.dart';
import 'package:deskilo/core/demo/data/till/demo_drawer_setup.dart';
import 'package:deskilo/core/demo/data/till/demo_till_rules.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_names.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show demoSessionProducts;
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The language the visitor has chosen in the app.
class _Chosen extends LocaleController {
  _Chosen(this.locale);
  final Locale locale;
  @override
  Future<Locale?> build() async => locale;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => DemoNames.language = 'en');

  test('built in German, the levels, places and tills read in German', () {
    DemoNames.language = 'de';
    final f = DemoFixture.build();
    expect(f.floorPlan.levels.map((l) => l.name), contains('Erdgeschoss'));
    expect(f.floorPlan.desks.map((d) => d.name), contains('Fensterplatz'));
    expect(
      demoDrawerTills.map((t) => t.name),
      containsAll(['Ladentheke', 'Marktstand', 'Bäckertheke']),
    );
  });

  test('built in German, the goods it sells and buys read in German', () {
    DemoNames.language = 'de';
    expect(DemoStockLedger.items.map((i) => i.name), containsAll(['Kaffeebohnen', 'Hafermilch', 'Tassen', 'Sirup']));
    expect(demoTillBeansName, 'Kaffeebohnen');
  });

  test('built in German, the studio\'s passes read in German', () {
    DemoNames.language = 'de';
    expect(demoStudioPasses.map((p) => p.name), ['10er-Karte', 'Probestunde']);
    expect(demoSessionProducts['ws-1']!.map((p) => p.name), containsAll(['10er-Karte', 'Probestunde']));
  });

  test('built in German, the stock places, the variants and the tagged goods read in German', () async {
    DemoNames.language = 'de';
    final config = DemoStockConfigCommands('ws-1');
    expect(
      [for (final id in [DemoStockPlace.main, DemoStockPlace.shelf, DemoStockPlace.back]) config.placeMap[id]!.name],
      ['Hauptlager', 'Regal A', 'Lagerraum'],
    );
    final dimensions = await config.dimensions('ws-1');
    expect(dimensions.map((d) => d.name), containsAll(['Farbe', 'Größe']));
    expect(dimensions.expand((d) => d.values).map((v) => v.label), containsAll(['Rot', 'Blau']));
    expect(DemoStockLedger.items.map((i) => i.name), containsAll(['Geschenkkorb', 'Äpfel, Kiste']));
    expect(demoTillBasketName, 'Geschenkkorb');
    expect(DemoDrawerSetup('EUR').places().places.map((p) => p.name), ['Hauptlager', 'Verkaufsfläche', 'Regal A']);
  });

  test('built without a language, they read in English', () {
    final f = DemoFixture.build();
    expect(f.floorPlan.levels.map((l) => l.name), contains('Ground floor'));
    expect(demoDrawerTills.first.name, 'Front counter');
  });

  test('a language the app does not ship reads English', () {
    DemoNames.language = 'pt';
    expect(DemoNames.language, 'en');
    expect(DemoNames.of(DemoName.windowDesk), 'Window desk');
  });

  test('entered in French, the session names its data in French and a Reset follows the language shown then', () async {
    final container = ProviderContainer(
      overrides: [
        localeControllerProvider.overrideWith(
          () => _Chosen(const Locale('fr')),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(localeControllerProvider.future);
    final first = container.read(demoSessionControllerProvider);
    expect(
      first.fixture.floorPlan.levels.map((l) => l.name),
      contains('Rez-de-chaussée'),
    );
    // the language changes: nothing is renamed in place
    await container
        .read(localeControllerProvider.notifier)
        .set(const Locale('it'));
    expect(
      container
          .read(demoSessionControllerProvider)
          .fixture
          .floorPlan
          .levels
          .map((l) => l.name),
      contains('Rez-de-chaussée'),
    );
    // a Reset names the new data in the language shown now
    container.read(demoSessionControllerProvider.notifier).reset();
    expect(
      container
          .read(demoSessionControllerProvider)
          .fixture
          .floorPlan
          .levels
          .map((l) => l.name),
      contains('Piano terra'),
    );
  });
}
