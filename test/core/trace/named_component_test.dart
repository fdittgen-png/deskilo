// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sale of an item made of others that is refused for a component says the component's name, on every way of selling;
// without a name the sentence stays the one of any shortage.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/app_failure_from.dart';
import 'package:deskilo/core/trace/named_component.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/money/application/issue_standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_missing_text.dart';
import 'package:deskilo/features/money/presentation/till_text.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/presentation/stock_config_text.dart';
import 'package:deskilo/features/stock/presentation/stock_refusal_words.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _en = AppLocalizationsEn();

/// The server's answer with [code], its [details] and the [hint] that names a component.
PostgrestException _refusal(String code, String? details, {String? hint}) =>
    PostgrestException(message: 'refused', code: code, details: details, hint: hint);

const _lots = '{"scope": "lots", "reason": "not_enough", "item_id": "i-1", "asked": "2", "held": "1", "expired": "0"}';
const _lotsExpired = '{"scope": "lots", "reason": "expired", "item_id": "i-1", "asked": "2", "held": "1", "expired": "3"}';
const _place = '{"item_id": "i-1", "place": "Bar", "have": "1", "asked": "2"}';
const _mainStore = '{"scope": "main_store", "item_id": "i-1", "held": "1", "asked": "2"}';

void main() {
  setUpAll(registerStockRefusals);

  test('the till names the component that is short, or past its date', () {
    expect(tillProblemText(_en, _refusal(DkCode.dkg03, _lots, hint: 'Milk')), _en.refusalComponentShortBy('Milk', '1', '2'));
    expect(tillProblemText(_en, _refusal(DkCode.dkg03, _lotsExpired, hint: 'Milk')), _en.refusalComponentExpired('Milk'));
    expect(tillProblemText(_en, _refusal(DkCode.dkg03, _lots)), _en.counterLotsShort('1', '2'));
  });

  test('a delivery and the confirmation of a charge name it, also after the failure was converted', () {
    final delivery = _refusal(DkCode.dkg03, _place, hint: 'Milk');
    expect(knownRefusalText(_en, delivery), _en.refusalComponentShortBy('Milk', '1', '2'));
    expect(knownRefusalText(_en, appFailureFrom(delivery)), _en.refusalComponentShortBy('Milk', '1', '2'));
    expect(knownRefusalText(_en, _refusal(DkCode.dkg03, _place)), _en.refusalStockShortAt('Bar', '1', '2'));

    expect(
      knownRefusalText(_en, _refusal(DkCode.dkg03, _mainStore, hint: 'Milk')),
      _en.refusalComponentShortBy('Milk', '1', '2'),
    );
    expect(knownRefusalText(_en, _refusal(DkCode.dkg15, _mainStore, hint: 'Milk')), _en.refusalComponentExpired('Milk'));
    expect(knownRefusalText(_en, _refusal(DkCode.dkg15, _mainStore)), _en.refusalMainStoreExpired('1', '2'));
  });

  test('a unit without a conversion names the component; a detail that cannot be read costs only the quantities', () {
    expect(knownRefusalText(_en, _refusal(DkCode.dkg02, null, hint: 'Beans')), _en.refusalComponentUnit('Beans'));
    expect(knownRefusalText(_en, _refusal(DkCode.dkg02, null, hint: '')), _en.refusalStockUnit);
    for (final details in [null, 'not json']) {
      expect(knownRefusalText(_en, _refusal(DkCode.dkg03, details, hint: 'Milk')), _en.refusalComponentShort('Milk'));
    }
  });

  test('a component tracked piece by piece is named at the till, on a charge and on a delivery', () {
    final till = _refusal(DkCode.dkg25, '{"line": 1}', hint: 'Mug');
    expect(tillProblemText(_en, till), _en.refusalComponentPieces('Mug'));
    expect(knownRefusalText(_en, till), _en.refusalComponentPieces('Mug'));
    final delivery = _refusal(DkCode.dkj11, '{"line_id": "l-1", "named": "0", "needed": "2"}', hint: 'Mug');
    expect(knownRefusalText(_en, appFailureFrom(delivery)), _en.refusalComponentPieces('Mug'));
    // without a component the sentences stay those of the item itself
    expect(knownRefusalText(_en, _refusal(DkCode.dkg25, null)), _en.refusalStockNamePieces);
    expect(namedComponentOf(_refusal(DkCode.dkj11, null)), isNull);
  });

  test('an invoice says the component beside the line it stopped, and only there', () {
    String said(String details, {String? hint}) =>
        standaloneMissingSentence(_en, standaloneRefusalKeys(_refusal(DkCode.dki01, details, hint: hint)));
    expect(
      said('line_2_stock_not_enough', hint: 'Milk'),
      _en.standaloneInvoiceMissing(
        _en.standaloneInvoiceMissingLine('2', _en.standaloneFieldOfComponent('Milk', _en.standaloneFieldStockShort)),
      ),
    );
    expect(
      said('line_2_stock_not_enough'),
      _en.standaloneInvoiceMissing(_en.standaloneInvoiceMissingLine('2', _en.standaloneFieldStockShort)),
    );
    expect(standaloneRefusalKeys(_refusal(DkCode.dki01, 'due_on', hint: 'Milk')), ['due_on']);
    // a price that moved writes colons of its own
    expect(said('line_1_unit_price:12:13'), contains('unit_price:12:13'));
  });

  test('a hint on any other refusal is not a component', () {
    expect(namedComponentOf(_refusal(DkCode.dkg08, null, hint: 'use another')), isNull);
    expect(namedComponentOf(StateError('x')), isNull);
  });

  test('an item made of others is refused at every door of the stock with its own sentence', () {
    final reason = StockRefusal.fromWire('composition_not_stocked');
    expect(stockProblemText(_en, StockConfigRefused('item_id', reason)), contains(_en.stockReasonCompositionNotStocked));
    expect(AppLocalizationsDe().stockReasonCompositionNotStocked, contains('Bestandteile'));
  });
}
