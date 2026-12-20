// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5120 -- a change of language or region changes how an amount LOOKS, never what it IS. For every amount, line, tax
// and invoice of the rounding table (test/fixtures/rounding_cases.json) and every format locale: the shown amount
// carries the same digits, the amount a person pastes back from it is the same minor units, a quantity written in the
// locale reads back as the same exact quantity, and the computed lines, taxes and totals do not move with the
// process locale.
import 'package:deskilo/core/format/amount_input.dart';
import 'package:deskilo/core/format/decimal_input.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import '../../parity/rounding_cases.dart';

const _locales = [
  'en_US',
  'en_GB',
  'fr_FR',
  'fr_CH',
  'de_DE',
  'de_CH',
  'de_AT',
  'it_IT',
  'it_CH',
  'es_ES',
];

String _digits(String text) => text.replaceAll(RegExp('[^0-9]'), '');

void main() {
  final amounts = [
    for (final a in roundingRows('amounts'))
      if (a['minor'] != null) a,
  ];

  for (final locale in _locales) {
    group(locale, () {
      final format = AppFormat(locale: locale, currencyCode: 'EUR');

      test('a shown amount carries the digits of the stored one', () {
        for (final a in amounts) {
          final currency = a['currency']! as String;
          final minor = a['minor']! as int;
          final canonical = AccountingAmount(currency, minor).toDecimalString();
          expect(
            _digits(format.money(minor, currency: currency)),
            _digits(canonical),
            reason: '${a['id']} $currency',
          );
          expect(
            minor.isNegative,
            format.money(minor, currency: currency).contains(RegExp('[-−]')),
            reason: '${a['id']} sign',
          );
        }
      });

      test('an amount pasted from its exact display reads back as the same minor units', () {
        for (final a in amounts) {
          final currency = a['currency']! as String;
          final minor = a['minor']! as int;
          final shown = format.exactMinor('$minor', currency);
          final pasted = shown
              .substring(0, shown.length - currency.length - 1)
              .replaceAll('−', '-');
          final read = format.readAmount(
            pasted,
            currency: currency,
            allowNegative: true,
          );
          expect(
            read.minor,
            minor,
            reason: '${a['id']}: "$pasted" in $locale (${read.problem})',
          );
          final field = amountInputText(
            minor,
            currency: currency,
            locale: locale,
          );
          expect(
            format
                .readAmount(field, currency: currency, allowNegative: true)
                .minor,
            minor,
            reason: '${a['id']} field',
          );
        }
      });

      test('a quantity and a unit price written in the locale read back as the same exact value', () {
        for (final l in roundingRows('lines')) {
          final quantity = ExactQuantity.parse(l['quantity']! as String);
          final written = format.quantity(quantity, grouped: false);
          expect(
            exactQuantityFromInput(written, locale: locale).value,
            quantity,
            reason: '${l['id']}: "$written"',
          );
          final price = ExactQuantity.parse(l['unit_price']! as String);
          final shownPrice = format.quantity(price, grouped: false);
          expect(
            exactQuantityFromInput(shownPrice, locale: locale).value,
            price,
            reason: '${l['id']} price: "$shownPrice"',
          );
        }
      });

      test('lines, taxes and invoices compute the same whatever the process locale', () {
        final before = Intl.defaultLocale;
        Intl.defaultLocale = locale;
        addTearDown(() => Intl.defaultLocale = before);
        final lines = {
          for (final l in roundingRows('lines')) l['id']! as String: l,
        };
        for (final l in lines.values) {
          final got = lineAmounts(l);
          expect(
            (got.net, got.tax, got.gross),
            (l['net'], l['tax'], l['gross']),
            reason: '${l['id']} in $locale',
          );
        }
        for (final t in roundingRows('taxes')) {
          expect(
            vatSplit(
              t['gross']! as int,
              double.parse(t['percent']! as String),
            ).netCents,
            t['net'],
            reason: '${t['id']}',
          );
        }
        for (final i in roundingRows('invoices')) {
          if (i['currency'] == null) continue;
          final ids = (i['lines']! as List).cast<String>();
          expect(
            ids.fold<int>(0, (s, id) => s + lineAmounts(lines[id]!).gross),
            i['gross'],
            reason: '${i['id']}',
          );
        }
      });
    });
  }
}
