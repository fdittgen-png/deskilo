// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4373 (CS11) -- a sale recorded offline prints a receipt that says it was recorded offline, with its number on the
// till and no receipt number, and states the tax it contains by VAT rate when every line knows its rate (half up once
// per rate); a line kept before the till knew its rate prints no split, and old stored prices still read.
import 'dart:convert';

import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/escpos_receipt.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/presentation/till_receipt.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

final _en = AppLocalizationsEn();
const _enFormat = AppFormat(locale: 'en', currencyCode: 'EUR');
const _till = (business: 'Épicerie', currency: 'EUR');

OfflineLine _line(
  String name,
  int unitMinor, {
  String quantity = '1',
  String? vat,
}) => OfflineLine(
  itemId: name,
  name: name,
  quantity: quantity,
  unitMinor: unitMinor,
  vatPercent: vat,
);

OfflineSale _sale(List<OfflineLine> lines, {int given = 5000}) {
  final total = lines.fold<int>(0, (a, l) => a + l.amountMinor);
  return OfflineSale(
    seq: 7,
    requestId: 'req-7',
    occurredAt: DateTime.utc(2026, 11, 28, 10),
    lines: lines,
    cashGivenMinor: given,
    changeMinor: given - total,
  );
}

String _roll(ReceiptPrint p) =>
    String.fromCharCodes(encodeReceipt(p, const EscposProfile()));

void main() {
  setUpAll(() async {
    await initializeDateFormatting('en');
    await initializeDateFormatting('fr');
  });

  test('the tax in each rate is taken from the gross sold at it, half up once per rate', () {
    final split = offlineVatSplit([
      _line('Coffee', 235, quantity: '2', vat: '5.5'),
      _line('Mug', 1200, vat: '20'),
      _line('Croissant', 120, vat: '5.5'),
    ]);
    // 5.5 %: 470 + 120 = 590 gross, 590 * 5.5 / 105.5 = 30.76 -> 31; 20 %: 1200 / 6 = 200
    expect(split, [
      (percent: '5.5', taxMinor: 31),
      (percent: '20', taxMinor: 200),
    ]);
  });

  test('a line without its rate, or with one that is not a rate, leaves the sale without a split', () {
    expect(
      offlineVatSplit([_line('Coffee', 235, vat: '5.5'), _line('Mug', 1200)]),
      isNull,
    );
    expect(offlineVatSplit([_line('Mug', 1200, vat: '120')]), isNull);
    expect(offlineVatSplit([_line('Mug', 1200, vat: '20%')]), isNull);
  });

  test('the rate is kept with the price and the line, and prices stored without one still read', () {
    const price = OfflinePrice(
      itemId: 'm',
      name: 'Mug',
      unit: 'pc',
      grossMinor: 1200,
      vatPercent: '20',
    );
    expect(
      OfflinePrice.fromJson(jsonDecode(jsonEncode(price.toJson()))).vatPercent,
      '20',
    );
    final old = OfflinePrice.fromJson({
      'item_id': 'm',
      'name': 'Mug',
      'unit': 'pc',
      'gross_minor': 1200,
    });
    expect(old.vatPercent, isNull);
    expect(old.toJson().containsKey('vat_percent'), isFalse);
    final line = _line('Mug', 1200, vat: '20');
    expect(
      OfflineLine.fromJson(jsonDecode(jsonEncode(line.toJson()))).vatPercent,
      '20',
    );
  });

  group('the offline receipt', () {
    ReceiptPrint receipt(OfflineSale sale, {int? copy}) => offlineReceiptOf(
      l10n: _en,
      fmt: const AppFormat(locale: 'en', currencyCode: 'EUR'),
      till: _till,
      sale: sale,
      copy: copy,
    );

    test('says it was recorded offline with its number on the till, and is not signed', () {
      final r = receipt(_sale([_line('Mug', 1200, vat: '20')]));
      expect(r.title, _en.tillOfflineRecorded(7));
      expect(r.title, isNot(contains('R-')));
      expect(r.footer, _en.tillOfflineNotSigned);
      expect(r.copyMark, isEmpty);
      expect(r.tenders.single.label, _en.tillReceiptCash);
      final roll = _roll(r);
      expect(roll, contains('Recorded offline'));
      expect(
        roll,
        contains('38.00'),
        reason: 'the change from 50.00 for 12.00',
      );
    });

    test('one rate is named on the tax line; several are listed under the total tax', () {
      final one = receipt(_sale([_line('Mug', 1200, vat: '20')]));
      expect(one.taxLabel, _en.tillOfflineTaxAt(_enFormat.ratePercent(20)));
      expect(one.tax, contains('2.00'));
      expect(one.taxSplit, isEmpty);

      final two = receipt(
        _sale([
          _line('Mug', 1200, vat: '20'),
          _line('Coffee', 235, quantity: '2', vat: '5.5'),
        ]),
      );
      expect(two.taxLabel, _en.tillReceiptTax);
      expect(
        two.tax,
        contains('2.25'),
        reason: '2.00 at 20 % and 0.25 (24.50 half up) at 5.5 %',
      );
      expect(two.taxSplit.map((t) => t.label), [
        _en.tillOfflineTaxAt(_enFormat.ratePercent(20)),
        _en.tillOfflineTaxAt(_enFormat.ratePercent(5.5)),
      ]);
      final roll = _roll(two);
      expect(
        roll.indexOf(_en.tillOfflineTaxAt(_enFormat.ratePercent(20))),
        greaterThan(roll.indexOf(_en.tillReceiptTax)),
      );
    });

    test(
      'a sale whose lines do not know their rate prints no tax line at all',
      () {
        final r = receipt(_sale([_line('Mug', 1200)]));
        expect(r.taxLabel, isEmpty);
        expect(_roll(r), isNot(contains(_en.tillReceiptTax)));
      },
    );

    test('a print after the first is marked as a copy', () {
      expect(
        receipt(_sale([_line('Mug', 1200, vat: '20')]), copy: 1).copyMark,
        _en.tillReceiptCopy('1'),
      );
    });

    test('the rate is written with the reader\'s decimal separator', () {
      final r = offlineReceiptOf(
        l10n: AppLocalizationsFr(),
        fmt: const AppFormat(locale: 'fr', currencyCode: 'EUR'),
        till: _till,
        sale: _sale([_line('Café', 235, vat: '5.5')]),
        copy: null,
      );
      expect(
        r.taxLabel,
        AppLocalizationsFr().tillOfflineTaxAt(
          const AppFormat(locale: 'fr', currencyCode: 'EUR').ratePercent(5.5),
        ),
      );
      expect(r.taxLabel, contains('5,5'));
    });
  });
}
