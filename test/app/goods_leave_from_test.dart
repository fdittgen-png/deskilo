// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery sheet names the one place the business sells from, as the server reads its setting; two places with the code,
// or none, are never guessed.
import 'dart:async';

import 'package:deskilo/app/goods_leave_from.dart';
import 'package:deskilo/core/settings/settings.dart' show SettingsSet;
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/domain/stock_queries.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/setting_place.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/setting_places_provider.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = Workspace(id: 'ws-1', name: 'W', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: 'x');
const _shop = SettingPlace(id: 'p-1', code: 'MAIN', path: 'Site B › Shop');
const _store = SettingPlace(id: 'p-2', code: 'MAIN', path: 'Site A › Store');

/// The place the goods leave from when the business sells from [setting] and has [places].
Future<String?> _leaveFrom(String setting, List<SettingPlace> places) async {
  final container = ProviderContainer(
    overrides: [
      goodsLeaveFromApp,
      currentWorkspaceProvider.overrideWith((ref) async => _ws),
      settingPlacesProvider.overrideWith((ref, _) async => places),
      currentSettingsProvider.overrideWith((ref) async => SettingsSet(const {}, {settingKeyInvoiceSalePlace: setting})),
    ],
  );
  addTearDown(container.dispose);
  container
    ..listen(goodsLeaveFromProvider, (_, _) {})
    ..listen(settingPlacesProvider('ws-1'), (_, _) {});
  await container.read(currentWorkspaceProvider.future);
  await container.read(settingPlacesProvider('ws-1').future);
  await container.read(currentSettingsProvider.future);
  return container.read(goodsLeaveFromProvider);
}

/// Two pages of what lies at a place; every other read is not asked for.
class _Pages implements StockQueries {
  final asked = <(String?, String?)>[];

  @override
  Future<StockPage<StockOnHandRow>> onHandPage(
    String workspaceId, {
    String? itemId,
    String? locationId,
    int limit = 50,
    StockCursor? after,
  }) async {
    asked.add((itemId, locationId));
    return StockPage(
      rows: [
        StockOnHandRow(
          workspaceId: workspaceId,
          itemId: itemId!,
          itemName: 'Mug',
          lotId: after == null ? 'lot-1' : 'lot-2',
          lotCode: null,
          locationId: locationId!,
          locationCode: 'MAIN',
          locationName: '',
          quantity: ExactQuantity.parse(after == null ? '20' : '5'),
          unit: 'C62',
        ),
      ],
      complete: after != null,
      next: after == null ? const {'version': 1} : null,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('what lies there of an item is every page of the stock of that place', () async {
    final pages = _Pages();
    final container = ProviderContainer(
      overrides: [
        goodsInStockApp,
        stockQueriesProvider.overrideWithValue(pages),
        currentWorkspaceProvider.overrideWith((ref) async => _ws),
        settingPlacesProvider.overrideWith((ref, _) async => const [_shop]),
        currentSettingsProvider.overrideWith((ref) async => SettingsSet(const {}, {settingKeyInvoiceSalePlace: 'MAIN'})),
      ],
    );
    addTearDown(container.dispose);
    container.listen(goodsInStockProvider('mug'), (_, _) {});
    await pumpEventQueue();
    final rows = container.read(goodsInStockProvider('mug')).value!;
    expect([for (final r in rows) r.quantity.text], ['20', '5']);
    expect(pages.asked, [('mug', 'p-1'), ('mug', 'p-1')]);
  });

  test('goods leave from the one place the business sells from; which of two is not guessed', () async {
    expect(await _leaveFrom('MAIN', const [_shop]), 'Site B › Shop');
    expect(await _leaveFrom('MAIN', const [SettingPlace(id: 'p-3', code: 'MAIN', path: 'MAIN', name: 'Entrepôt')]), 'MAIN · Entrepôt');
    expect(await _leaveFrom('MAIN', const [SettingPlace(id: 'p-3', code: 'MAIN', path: 'MAIN', name: 'MAIN')]), 'MAIN');
    expect(await _leaveFrom('', const [_shop]), 'Site B › Shop', reason: 'without a word it is MAIN, as the server reads it');
    expect(await _leaveFrom('MAIN', const [_shop, _store]), isNull);
    expect(await _leaveFrom('BACK', const [_shop, _store]), isNull);
  });

  test('the place is being read until the business, its settings and its places have answered, or one was refused', () async {
    Future<(bool, bool)> reading(Future<List<SettingPlace>> Function() places) async {
      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          goodsPlaceReadingApp,
          currentWorkspaceProvider.overrideWith((ref) async => _ws),
          settingPlacesProvider.overrideWith((ref, _) => places()),
          currentSettingsProvider.overrideWith((ref) async => SettingsSet(const {}, {settingKeyInvoiceSalePlace: 'MAIN'})),
        ],
      );
      addTearDown(container.dispose);
      container.listen(goodsPlaceReadingProvider, (_, _) {});
      final first = container.read(goodsPlaceReadingProvider);
      await pumpEventQueue();
      return (first, container.read(goodsPlaceReadingProvider));
    }

    expect(await reading(() async => const [_shop]), (true, false));
    expect(await reading(() => Completer<List<SettingPlace>>().future), (true, true));
    expect(await reading(() async => throw StateError('no answer')), (true, false));
  });
}
