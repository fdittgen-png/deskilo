// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The limit of a link as the app reads it: a percent is only taken with one decimal, the Demo weighs a change of a linked
// order as the server does (percent, amount, line by line, against the order as first sent), and whoever is asked reads the
// reason with the figures and the limit it passes.
import 'package:deskilo/core/demo/data/fake_counterpart_limits.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/domain/counterpart.dart';
import 'package:deskilo/features/money/presentation/orders/link_limit_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

/// Terms of one line of [quantity] at [price] cents.
CounterpartTerms _terms(num quantity, int price, {String text = 'Oak desk'}) => CounterpartTerms.fromJson({
  'reference': 'A',
  'currency': 'EUR',
  'net_cents': (quantity * price).round(),
  'lines': [
    {'id': 'l1', 'description': text, 'quantity': '$quantity', 'unit_price_cents': price},
  ],
});

/// The Demo's verdict on a change to [asked] of an order sent as 5 at 100.00.
WeighedChange? _weigh(CounterpartTerms asked, LinkAutoLimit limit, {CounterpartTerms? own}) => weighDemoChange(
  first: _terms(5, 10000),
  own: own ?? _terms(5, 10000),
  asked: asked,
  matches: const {},
  limit: limit,
);

void main() {
  const five = LinkAutoLimit(percentTenths: 50);

  test('a percent has one decimal and is between 0 and 100', () {
    expect([0, 2.5, 100, 2.55, -1, 100.1].map(LinkAutoLimit.tenthsOf), [0, 25, 1000, null, null, null]);
  });

  test('the Demo weighs a change as the server does', () {
    expect(_weigh(_terms(5, 15000), five)?.asks, LimitReason.total);
    expect(_weigh(_terms(5, 10500), five)?.asks, isNull);
    expect(_weigh(_terms(5, 10501), five)?.asks, LimitReason.total);
    expect(_weigh(_terms(2.5, 20000), five)?.asks, LimitReason.price);
    expect(_weigh(_terms(5, 10000, text: 'Pine desk'), five)?.asks, LimitReason.thing);
    expect(_weigh(_terms(5, 10001), const LinkAutoLimit())?.asks, LimitReason.noLimit);
    expect(_weigh(_terms(5, 10000), const LinkAutoLimit()), isNull, reason: 'the day alone is not weighed');
    expect(_weigh(_terms(5, 10500), five, own: _terms(5, 10400))?.asks, isNull, reason: 'the order as sent is the measure');
  });

  test('a price with VAT is measured by itself, whatever the price before VAT beside it says', () {
    CounterpartTerms order(int first, int second) => CounterpartTerms.fromJson({
      'reference': 'A',
      'currency': 'EUR',
      'net_cents': [first, second].fold<int>(0, (sum, cents) => sum + (2 * cents / 1.2).round()),
      'lines': [
        for (final (i, cents) in [first, second].indexed)
          {
            'id': 'l$i',
            'description': 'Shelf $i',
            'quantity': '2',
            'unit_price_cents': 14167,
            'price_with_vat': {'cents': cents, 'percent': 20},
          },
      ],
    });
    WeighedChange? then(int first, int second) => weighDemoChange(
      first: order(17000, 17000),
      own: order(17000, 17000),
      asked: order(first, second),
      matches: const {},
      limit: const LinkAutoLimit(percentTenths: 100),
    );
    final dearer = then(27000, 7000);
    expect((dearer?.asks, dearer?.line, dearer?.was, dearer?.now), (LimitReason.price, 'Shelf 0', 14167, 22500));
    expect(then(17500, 16500)?.asks, isNull);
  });

  test('a server that knows no limit is read as one that asks about every change', () {
    final read = LinkAutoAccept.of(
      JsonReader.of({'auto_accept': true, 'auto_accept_since': '2026-12-26T08:00:00Z'}, context: 'test'),
    );
    expect((read?.limit.isEmpty, read?.notice), (true, false));
  });

  test('an amount alone looks at each line in money too', () {
    const hundred = LinkAutoLimit(cents: 10000);
    WeighedChange? then(num quantity, int price) => weighDemoChange(
      first: _terms(10, 5000),
      own: _terms(10, 5000),
      asked: _terms(quantity, price),
      matches: const {},
      limit: hundred,
    );
    final swap = then(5, 10000)!;
    expect((swap.asks, swap.line, swap.overAmount), (LimitReason.price, 'Oak desk', true), reason: 'the total is the same');
    expect(then(15, 4000)?.asks, LimitReason.quantity);
    expect(then(8, 6000)?.asks, isNull, reason: 'both exactly at the amount');
    expect(then(8, 6001)?.asks, LimitReason.price);
    expect(
      limitReasonWords(AppLocalizationsEn(), AppFormat.fallback, swap, currency: 'EUR'),
      allOf(contains('Oak desk'), contains('For the quantity first sent')),
    );
  });

  test('a total that its lines do not give is not measured', () {
    final said = CounterpartTerms.fromJson(const {
      'reference': 'A',
      'currency': 'EUR',
      'net_cents': 50000,
      'lines': [
        {'id': 'l1', 'description': 'Oak desk', 'quantity': '5', 'unit_price_cents': 10100},
      ],
    });
    expect(_weigh(said, five)?.asks, LimitReason.unknown);
  });

  test('whoever is asked reads why', () {
    final weighed = WeighedChange.of(
      JsonReader.of({'percent': 5, 'asks': 'total', 'was': 50000, 'now': 75000, 'over': 'percent'}, context: 'test'),
    );
    final words = limitReasonWords(AppLocalizationsEn(), AppFormat.fallback, weighed!, currency: 'EUR')!;
    expect(words, allOf(startsWith('The total rises from'), contains('500'), contains('750'), contains('more than the 5%')));
    expect(WeighedChange.of(null), isNull);
  });
}
