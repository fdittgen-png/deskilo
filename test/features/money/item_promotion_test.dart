// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4681 -- an item's promotion runs on the business dates within its days, an open end being no limit; it is what the
// server's check refuses, as a problem of the draft; a quote or an invoice line picked on a day it runs takes its price.
import 'package:deskilo/features/money/application/save_service.dart';
import 'package:deskilo/features/money/domain/invoice_services.dart';
import 'package:deskilo/features/money/domain/item_promotion_row.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:flutter_test/flutter_test.dart';

final _mon = DateTime(2026, 12, 7);
final _sun = DateTime(2026, 12, 13);

void main() {
  group('runsOn', () {
    final week = ItemPromotion(priceCents: 800, from: _mon, until: _sun);
    test('from its first day to its last, both included', () {
      expect(week.runsOn(_mon), isTrue);
      expect(week.runsOn(_sun), isTrue);
      expect(week.runsOn(DateTime(2026, 12, 6)), isFalse);
      expect(week.runsOn(DateTime(2026, 12, 14)), isFalse);
    });
    test('an open end is no limit on that side', () {
      expect(const ItemPromotion(priceCents: 800).runsOn(DateTime(1999)), isTrue);
      expect(ItemPromotion(priceCents: 800, from: _mon).runsOn(DateTime(2099)), isTrue);
      expect(ItemPromotion(priceCents: 800, until: _sun).runsOn(DateTime(1999)), isTrue);
    });
    test('no price is no promotion', () => expect(ItemPromotion.none.runsOn(_mon), isFalse));
  });

  test('the item sells at its promotion only while the promotions are on and it runs', () {
    final item = ServiceItem(
      id: 'i',
      workspaceId: 'w',
      name: 'Basket',
      priceCents: 1000,
      active: true,
      promotion: ItemPromotion(priceCents: 800, from: _mon, until: _sun),
    );
    expect(item.priceOn(_mon, promotionsOn: true), 800);
    expect(item.priceOn(_mon, promotionsOn: false), 1000);
    expect(item.priceOn(DateTime(2026, 12, 14), promotionsOn: true), 1000);
  });

  test('a line picked on a day it runs takes the promotional price, and keeps the rest', () {
    const s = InvoiceService(
      id: 'c',
      name: 'Coffee',
      priceCents: 150,
      vatRateId: 'v',
      promotion: ItemPromotion(priceCents: 120),
    );
    final picked = s.on(_mon, promotionsOn: true);
    expect([picked.priceCents, picked.name, picked.vatRateId], [120, 'Coffee', 'v']);
    expect(s.on(_mon, promotionsOn: false).priceCents, 150);
  });

  group('the draft holds the server\'s rules', () {
    Set<ServiceProblem> problems(ItemPromotion p, {bool isPrice = true}) =>
        serviceProblems(ServiceDraft(name: 'Basket', priceCents: 1000, promotion: p, promotionIsPrice: isPrice));
    test('above zero and below the regular price', () {
      expect(problems(const ItemPromotion(priceCents: 999)), isEmpty);
      expect(problems(const ItemPromotion(priceCents: 1000)), {ServiceProblem.promotionPrice});
      expect(problems(const ItemPromotion(priceCents: 0)), {ServiceProblem.promotionPrice});
    });
    test('its last day on or after its first', () {
      expect(problems(ItemPromotion(priceCents: 800, from: _mon, until: _mon)), isEmpty);
      expect(problems(ItemPromotion(priceCents: 800, from: _sun, until: _mon)), {ServiceProblem.promotionDates});
    });
    test(
      'a typed price that is not one',
      () => expect(problems(ItemPromotion.none, isPrice: false), {ServiceProblem.promotionPrice}),
    );
  });

  test('written as the row the server checks, and read back', () {
    final p = ItemPromotion(priceCents: 800, from: _mon, until: _sun);
    expect(itemPromotionRow(p), {'promo_price_cents': 800, 'promo_from': '2026-12-07', 'promo_until': '2026-12-13'});
    expect(itemPromotionFromRow(itemPromotionRow(p)), p);
    expect(itemPromotionRow(ItemPromotion.none), {'promo_price_cents': null, 'promo_from': null, 'promo_until': null});
    expect(itemPromotionFromRow(const {'promo_price_cents': null}), ItemPromotion.none);
  });
}
