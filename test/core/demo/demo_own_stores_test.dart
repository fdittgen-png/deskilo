// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5163 — the stores a Demo space starts with empty are declared once
// ([DemoOwnStores]) and are still each space's own: two spaces never share
// one instance, so nothing of one answers for the other.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  test('every space other than the main one holds its own empty stores', () {
    final f = DemoFixture.build();
    final others = DemoSpaceKey.values
        .where((k) => k != DemoSpaceKey.home)
        .map(f.space)
        .toList();
    expect(others.whereType<DemoOwnStores>(), hasLength(others.length));
  });

  test('the credits of two spaces are different objects', () {
    final f = DemoFixture.build();
    final shop = f.space(DemoSpaceKey.shop);
    final studio = f.space(DemoSpaceKey.studio);
    expect(identical(shop.credits, studio.credits), isFalse);
    expect(identical(shop.roles, studio.roles), isFalse);
    expect(identical(shop.planResources, studio.planResources), isFalse);
    final all = DemoSpaceKey.values.map((k) => f.space(k).credits).toList();
    expect(all.toSet(), hasLength(all.length));
  });
}
