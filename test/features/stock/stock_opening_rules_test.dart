// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of "Enter what is on your shelves" without a page: the place a line starts with, what is missing in a line,
// the cost of a line rounded once, the cut into requests of 200 lines, and the line a refusal names.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/stock/domain/item_group_params.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_opening.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

/// An item tracked as [tracking] says.
StockOpeningItem _item({ItemTracking tracking = ItemTracking.none, bool perPiece = false}) =>
    StockOpeningItem(itemId: 'chair', name: 'Chair', unit: 'pcs', tracking: tracking, perPiece: perPiece);

/// Reads [typed] in the English format, in euros.
StockOpeningRead _read(StockOpeningTyped typed, {StockOpeningItem? item, String locale = 'en_US'}) =>
    readStockOpening(item ?? _item(), typed, locale: locale, currency: 'EUR');

/// The cost of [quantity] at [cost] each in minor units of [currency].
int? _total(String quantity, String cost, [String currency = 'EUR']) =>
    stockOpeningTotalMinor(ExactQuantity.parse(quantity), ExactQuantity.parse(cost), currency);

void main() {
  test('a line starts at the home place, else at the only place, else the person picks', () {
    expect(stockOpeningPlace(home: 'b', places: ['a', 'b']), 'b');
    expect(stockOpeningPlace(home: null, places: ['a']), 'a');
    expect(stockOpeningPlace(home: null, places: ['a', 'b']), isNull);
    expect(stockOpeningPlace(home: 'closed', places: ['a', 'b']), isNull);
    expect(stockOpeningPlace(home: null, places: []), isNull);
  });

  test('the cost of a line is that of one times the quantity, rounded once', () {
    expect(_total('14', '120'), 168000);
    expect(_total('1000', '0.035'), 3500);
    // rounding the price first would say 4.00
    expect(_total('100', '0.035'), 350);
    expect(_total('1', '0.005'), 1);
    expect(_total('0.333', '9.99'), 333);
    expect(_total('3', '120', 'JPY'), 360);
    expect(_total('2', '1.2345', 'KWD'), 2469);
    expect(_total('0', '9'), 0);
    expect(_total('999999999999', '999999999999'), isNull);
  });

  test('a line without a quantity is nothing to send, whatever else stands in it', () {
    expect(_read(const StockOpeningTyped(unitCost: '5', placeId: 'main')), (line: null, problem: null));
  });

  test('what is missing in a line is said, the first thing first', () {
    StockOpeningProblem? problem(StockOpeningTyped typed, [StockOpeningItem? item]) => _read(typed, item: item).problem;
    final dated = _item(tracking: ItemTracking.expiry);
    expect(problem(const StockOpeningTyped(quantity: '0', placeId: 'main')), StockOpeningProblem.quantity);
    expect(problem(const StockOpeningTyped(quantity: '1.1234567', placeId: 'main')), StockOpeningProblem.quantity);
    expect(problem(const StockOpeningTyped(quantity: '3')), StockOpeningProblem.place);
    expect(
      problem(const StockOpeningTyped(quantity: '3', placeId: 'main', unitCost: '1.2.3')),
      StockOpeningProblem.unitCost,
    );
    expect(problem(const StockOpeningTyped(quantity: '3', placeId: 'main'), dated), StockOpeningProblem.lotCode);
    expect(
      problem(const StockOpeningTyped(quantity: '3', placeId: 'main', lotCode: 'L1'), dated),
      StockOpeningProblem.expiry,
    );
  });

  test('a line is read in the format of the person, and an empty cost is not known, never 0', () {
    final german = _read(
      const StockOpeningTyped(quantity: '1,5', unitCost: '1.250,40', placeId: 'main'),
      locale: 'de_DE',
    );
    expect((german.line!.quantity, german.line!.totalCostMinor), ('1.5', 187560));
    expect(_read(const StockOpeningTyped(quantity: '2', placeId: 'main')).line!.totalCostMinor, isNull);
    expect(_read(const StockOpeningTyped(quantity: '2', unitCost: '0', placeId: 'main')).line!.totalCostMinor, 0);
  });

  test('the quantity of pieces with a tag each follows the tags', () {
    final read = _read(
      const StockOpeningTyped(placeId: 'main', unitCost: '10', pieces: ['A', 'B', 'C']),
      item: _item(perPiece: true),
    );
    expect((read.line!.quantity, read.line!.totalCostMinor), ('3', 3000));
    expect(read.line!.tags, ['A', 'B', 'C']);
  });

  test('201 lines go in two requests, 200 in one, none in none', () {
    List<int> sizes(int n) => [for (final r in stockOpeningRequests(List.generate(n, (i) => i))) r.length];
    expect(sizes(0), isEmpty);
    expect(sizes(200), [200]);
    expect(sizes(201), [200, 1]);
  });

  test('a refusal names its line', () {
    expect(stockOpeningRefusedLine(const StockConfigRefused('lines[12].quantity', StockRefusal.quantityInvalid)), 12);
    expect(stockOpeningRefusedLine(const StockTagRefused(DkCode.dkg25, {'line': 3})), 2);
    expect(stockOpeningRefusedLine(const StockConfigRefused('request', StockRefusal.malformed)), isNull);
    expect(stockOpeningRefusedLine(StateError('x')), isNull);
  });
}
