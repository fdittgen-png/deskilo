// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4819 -- the names in the Demo's data (its levels, places, tills, goods, stock places and variants) in the
// language the visitor saw when the Demo was entered or reset, the way a
// business names its own things in its own language. They are fixed for the
// session: a later change of language renames nothing until the next Reset,
// which would otherwise throw away what the visitor did. Anything built without
// a language (a test, a tool) reads them in English.
import 'package:flutter/widgets.dart' show Locale;

import '../../l10n/app_localizations.dart';
import '../l10n/context_l10n.dart';
import '../trace/trace_logger.dart';

/// A thing of the Demo's data that carries a name in the visitor's language.
enum DemoName {
  groundFloor,
  firstFloor,
  parking,
  windowDesk,
  mainRoom,
  boardroom,
  frontCounter,
  marketStall,
  bakeryCounter,
  coffeeBeans,
  oatMilk,
  mugs,
  syrup,
  bottleDeposit,
  installationCable,
  cleaningCloths,
  postcards,
  tenClassCard,
  trialClass,
  mainStore,
  shelfA,
  centralDepot,
  studioCupboard,
  salesFloor,
  backRoom,
  depotReserve,
  eyeLevel,
  branchShop,
  giftBasket,
  coffeeSet,
  applesCrate,
  colour,
  size,
  red,
  blue,
  sessionNote,
}

/// The language the Demo's names are written in, fixed when its data is built.
abstract final class DemoNames {
  static String _language = 'en';

  /// The language the next Demo data is built in; English for one the app does not ship, or could not fetch before the
  /// Demo was entered.
  static String get language => _language;
  static set language(String code) {
    final here = loadedAppLocalizations(Locale(code)) != null;
    if (!here) TraceLogger.instance.warn('demo', 'no words in "$code": the Demo is named in English');
    _language = here ? code : 'en';
  }

  /// [name] in [language].
  static String of(DemoName name) {
    final l = loadedAppLocalizations(Locale(_language)) ?? englishL10n;
    return switch (name) {
      DemoName.groundFloor => l.demoNameGroundFloor,
      DemoName.firstFloor => l.demoNameFirstFloor,
      DemoName.parking => l.demoNameParking,
      DemoName.windowDesk => l.demoNameWindowDesk,
      DemoName.mainRoom => l.demoNameMainRoom,
      DemoName.boardroom => l.demoNameBoardroom,
      DemoName.frontCounter => l.demoNameFrontCounter,
      DemoName.marketStall => l.demoNameMarketStall,
      DemoName.bakeryCounter => l.demoNameBakeryCounter,
      DemoName.coffeeBeans => l.demoNameCoffeeBeans,
      DemoName.oatMilk => l.demoNameOatMilk,
      DemoName.mugs => l.demoNameMugs,
      DemoName.syrup => l.demoNameSyrup,
      DemoName.bottleDeposit => l.demoNameBottleDeposit,
      DemoName.installationCable => l.demoNameInstallationCable,
      DemoName.cleaningCloths => l.demoNameCleaningCloths,
      DemoName.postcards => l.demoNamePostcards,
      DemoName.tenClassCard => l.demoNameTenClassCard,
      DemoName.trialClass => l.demoNameTrialClass,
      DemoName.sessionNote => l.demoNameSessionNote, // #5253
      _ => _stock(l, name),
    };
  }

  /// #4819 -- the stock's places, items and variants (a word of the app's own where it has one).
  static String _stock(AppLocalizations l, DemoName name) => switch (name) {
    DemoName.mainStore => l.demoNameMainStore,
    DemoName.shelfA => l.demoNameShelfA,
    DemoName.centralDepot => l.demoNameCentralDepot,
    DemoName.studioCupboard => l.demoNameStudioCupboard,
    DemoName.salesFloor => l.demoNameSalesFloor,
    DemoName.backRoom => l.demoNameBackRoom,
    DemoName.depotReserve => l.demoNameDepotReserve,
    DemoName.eyeLevel => l.demoNameEyeLevel,
    DemoName.branchShop => l.demoNameBranchShop,
    DemoName.giftBasket => l.demoNameGiftBasket,
    DemoName.coffeeSet => l.demoNameCoffeeSet,
    DemoName.applesCrate => l.demoNameApplesCrate,
    DemoName.colour => l.coloursHexLabel,
    DemoName.size => l.demoNameSize,
    DemoName.red => l.demoNameRed,
    DemoName.blue => l.demoNameBlue,
    _ => throw ArgumentError.value(name, 'name', 'not a stock name'),
  };
}
