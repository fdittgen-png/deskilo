// SPDX-License-Identifier: AGPL-3.0-or-later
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

  test('whoever is asked reads why', () {
    final weighed = WeighedChange.of(
      JsonReader.of({'percent': 5, 'asks': 'total', 'was': 50000, 'now': 75000, 'over': 'percent'}, context: 'test'),
    );
    final words = limitReasonWords(AppLocalizationsEn(), AppFormat.fallback, weighed!, currency: 'EUR')!;
    expect(words, allOf(startsWith('The total rises from'), contains('500'), contains('750'), contains('more than the 5 %')));
    expect(WeighedChange.of(null), isNull);
  });
}
