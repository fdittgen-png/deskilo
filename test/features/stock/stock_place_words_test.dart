// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4812 -- how the stock's lists name a place and a unit: the server's places and the road by the app's word in the reader's
// language, never their code; a place of the business by its address and name; a piece by the app's word, a symbol as it is.
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/presentation/stock_place_text.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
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

  test('a place of the business keeps its address, with its name beside it', () {
    expect(stockPlaceShown(en, _place('warehouse', 'MAIN', name: 'Main store'), '-'), 'MAIN · Main store');
    expect(stockPlaceShown(en, _place('shelf', 'S1'), '-'), 'S1');
  });

  test('a piece is the app\'s word in the reader\'s language; a symbol stays as it is', () {
    expect(stockUnitWord(de, 'piece'), isNot('piece'));
    expect(stockUnitWord(de, 'piece'), de.standaloneUnitPiece);
    expect(stockUnitWord(de, 'kg'), 'kg');
  });
}
