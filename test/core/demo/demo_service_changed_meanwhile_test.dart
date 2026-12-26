// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two forms open on one item of the Demo: the one saved second is told of the value the first one changed, and of no
// other, as the server tells it.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/service_saved_values.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final terms = (DemoFixture.build()..space(DemoSpaceKey.home)).money.commercialTerms;

  /// A new item, as both forms were opened with it.
  Future<ServiceItem> opened() => terms.createService('ws-1', name: 'Coffee', priceCents: 450);

  /// What is stored of [service] now.
  Future<ServiceItem> stored(ServiceItem service) async =>
      (await terms.fetchServices('ws-1', includeInactive: true)).firstWhere((s) => s.id == service.id);

  test('the second form is told of the price and not of the name', () async {
    final seen = await opened();
    await terms.updateService(seen, const ServiceChange(priceCents: 480));
    final refusal = await terms
        .updateService(seen, const ServiceChange(name: 'Espresso', priceCents: 500))
        .then<Object?>((_) => null, onError: (Object e) => e);
    final price = (refusal! as ServiceChangedMeanwhile).values.single;
    expect((price.column, price.seen, price.now), ('price_cents', 450, 480));
    expect(price.changedAt, isNotNull);
    expect(price.changedBy, isNotEmpty);
    expect((await stored(seen)).name, 'Coffee', reason: 'nothing of a refused save is stored');
  });

  test('two forms that change different values both succeed, and the same value twice is simply there', () async {
    final seen = await opened();
    await terms.updateService(seen, const ServiceChange(priceCents: 480));
    await terms.updateService(seen, const ServiceChange(name: 'Espresso'));
    await terms.updateService(seen, const ServiceChange(priceCents: 480));
    final now = await stored(seen);
    expect((now.name, now.priceCents), ('Espresso', 480));
  });

  test('told of the price, the person keeps their own', () async {
    final seen = await opened();
    await terms.updateService(seen, const ServiceChange(priceCents: 480));
    await terms.updateService(seen, const ServiceChange(priceCents: 500, told: {'price_cents': 480}));
    expect((await stored(seen)).priceCents, 500);
  });
}
