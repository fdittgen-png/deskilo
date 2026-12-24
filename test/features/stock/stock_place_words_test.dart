// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4812 -- how the stock's lists name a place and a unit: the server's places and the road by the app's word in the reader's
// language, never their code; a place of the business by its address and name; a piece by the app's word, a symbol as it is.
import 'package:deskilo/core/i18n/stock_quantity_text.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/presentation/stock_place_text.dart';
import 'package:deskilo/features/stock/presentation/stock_places_list.dart' show stockPlaceKindShown;
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

StockPlaceConfig _place(String kind, String code, {String name = '', bool virtual = false}) => StockPlaceConfig(
  id: code,
  revision: 1,
  kind: kind,
  code: code,
  name: name,
  barcode: null,
  parentId: null,
  active: true,
  virtual: virtual,
);

void main() {
  final de = AppLocalizationsDe();
  final en = AppLocalizationsEn();

  test('the server\'s places and the road are named in the reader\'s language, never by their code', () {
    expect(stockPlaceShown(de, _place('customer', 'CUSTOMER', virtual: true), '-'), de.invoicingColCustomer);
    expect(stockPlaceShown(de, _place('supplier', 'SUPPLIER', virtual: true), '-'), de.purchasesSupplier);
    expect(stockPlaceShown(de, _place('loss', 'LOSS', virtual: true), '-'), de.stockPlaceLoss);
    expect(stockPlaceShown(en, _place('in_transit', 'TRANSIT', name: 'In transit'), '-'), en.stockPlaceInTransit);
    expect(de.invoicingColCustomer, isNot('CUSTOMER'));
  });

  test('every kind of place the server knows, and one it may learn, is said in words', () {
    const wire = ['site', 'warehouse', 'zone', 'aisle', 'bay', 'shelf', 'bin', 'in_transit', 'supplier', 'customer', 'loss', 'opening', 'cold_room'];
    for (final language in ['en', 'fr', 'de', 'es', 'it']) {
      final l10n = lookupAppLocalizations(Locale(language));
      for (final kind in wire) {
        final said = stockPlaceKindShown(l10n, _place(kind, 'X', virtual: ['supplier', 'customer', 'loss', 'opening'].contains(kind)));
        expect(said, isNotEmpty);
        expect(said, isNot(kind), reason: '$language: $kind is the server\'s word');
        expect(said, isNot(contains('_')));
      }
      expect(stockPlaceKindShown(l10n, _place('in_transit', 'TRANSIT')), l10n.stockPlaceInTransit);
      expect(stockPlaceKindShown(l10n, _place('cold_room', 'C1')), l10n.stockPlaceKindOther);
    }
    expect(en.stockPlaceInTransit, 'On the way');
  });

  test('a place of the business keeps its address, with its name beside it', () {
    expect(stockPlaceShown(en, _place('warehouse', 'MAIN', name: 'Main store'), '-'), 'MAIN · Main store');
    expect(stockPlaceShown(en, _place('shelf', 'S1'), '-'), 'S1');
  });

  test('a piece is the app\'s word in the reader\'s language; a symbol stays as it is', () {
    expect(stockUnitWord(de, 'piece'), isNot('piece'));
    expect(stockUnitWord(de, 'piece'), de.standaloneUnitPiece);
    expect(stockUnitWord(de, 'kg'), 'kg');
  });

  /// [amount] in [unit] as a list says it in [language].
  String said(String language, String amount, [String unit = 'piece']) =>
      stockQuantityText(lookupAppLocalizations(Locale(language)), ExactQuantity.parse(amount), amount, unit);

  test('a quantity of pieces has the plural of the reader, none and one included', () {
    final words = {for (final language in ['en', 'fr', 'de', 'es', 'it']) language: [for (final amount in ['0', '1', '6']) said(language, amount)]};
    expect(words, {
      'en': ['0 pieces', '1 piece', '6 pieces'],
      'fr': ['0 pièce', '1 pièce', '6 pièces'],
      'de': ['0 Stück', '1 Stück', '6 Stück'],
      'es': ['0 piezas', '1 pieza', '6 piezas'],
      'it': ['0 pezzi', '1 pezzo', '6 pezzi'],
    });
  });

  test('any other unit follows the number as it is, and a unit nobody could read leaves the number alone', () {
    expect(said('en', '2.5', 'kg'), '2.5 kg');
    expect(said('fr', '1', 'kg'), '1 kg');
    expect(said('en', '3', ''), '3');
  });
}
