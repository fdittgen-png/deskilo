// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4578 -- the studio's passes at the till, as the app composes them (tillPassKeysFromApp): each active session product
// that names an active till catalogue item is a key of that item, named by the product and priced as the item; an
// archived product, one with no item, or one whose item is no longer sold is not; nothing while the passes are off.
import 'package:deskilo/app/till_wiring.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show servicesProvider;
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/money/providers/use_catalogue_providers.dart';
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:deskilo/features/sessions/providers/session_product_providers.dart' show sessionProductsProvider;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart' show enabledFeaturesSyncProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

SessionProduct _product(String id, String name, {String? item, bool active = true}) => SessionProduct(
  id: id,
  kind: SessionProductKind.sessionPass,
  name: name,
  sessions: 10,
  validityDays: 180,
  priceMinor: 12000,
  currency: 'EUR',
  catalogueItemId: item,
  active: active,
);

ServiceItem _item(String id, int price, {bool active = true}) =>
    ServiceItem(id: id, workspaceId: 'ws-1', name: 'item $id', priceCents: price, active: active);

/// A pass of the use catalogue, sold by the coworking side.
CatalogueEntry _entry(String id, String name, CatalogueOwner owner, {String? item, bool active = true}) => CatalogueEntry(
  id: id, kind: UseKind.pass, unit: PriceUnit.halfDay, name: name, priceMinor: 9000,
  currency: 'EUR', active: active, owner: owner, catalogueItemId: item,
);

/// The use catalogue's entries as the server lists them.
class _Catalogue extends InMemoryUseCatalogue {
  @override
  Future<List<CatalogueEntry>> entries(String workspaceId) async => [
    _entry('c-ten', '10 half-days', CatalogueOwner.carnets, item: 'svc-ten'),
    _entry('d-five', '5-day pack', CatalogueOwner.dayPackages, item: 'svc-trial'),
    _entry('c-old', 'Old carnet', CatalogueOwner.carnets, item: 'svc-trial', active: false),
    _entry('c-none', 'Not at the till', CatalogueOwner.carnets),
  ];
}

Future<List<(String, String, int?)>> _keys({required bool on, bool catalogue = false}) async {
  final c = ProviderContainer(
    overrides: [
      tillPassKeysFromApp,
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.standaloneInvoicing,
        WorkspaceFeature.invoiceCreditNotes,
        WorkspaceFeature.sessions,
        if (on) WorkspaceFeature.sessionPasses,
        if (catalogue) WorkspaceFeature.useCatalogue,
      }),
      useCatalogueRepositoryProvider.overrideWithValue(_Catalogue()),
      servicesProvider.overrideWith(
        (ref) async => [_item('svc-ten', 12500), _item('svc-trial', 1500), _item('svc-gone', 900, active: false)],
      ),
      sessionProductsProvider('ws-1').overrideWith(
        (ref) async => [
          _product('p-ten', 'Ten classes', item: 'svc-ten'),
          _product('p-trial', 'Trial', item: 'svc-trial'),
          _product('p-old', 'Old pass', item: 'svc-trial', active: false),
          _product('p-none', 'Not at the till'),
          _product('p-gone', 'Item no longer sold', item: 'svc-gone'),
        ],
      ),
    ],
  );
  addTearDown(c.dispose);
  await c.read(servicesProvider.future);
  await c.read(sessionProductsProvider('ws-1').future);
  final keeps = c.listen(useCatalogueProvider('ws-1'), (_, _) {});
  await c.read(useCatalogueProvider('ws-1').future);
  addTearDown(keeps.close);
  return [for (final k in c.read(tillPassKeysProvider('ws-1'))) (k.id, k.name, k.grossMinor)];
}

void main() {
  test(
    'each active product with an active till item is a key of that item, named by the product and priced as the item',
    () async {
      expect(await _keys(on: true), [('svc-ten', 'Ten classes', 12500), ('svc-trial', 'Trial', 1500)]);
    },
  );

  test('with the use catalogue on, a carnet and a day package named a till key are keys too, kept in stock or not', () async {
    expect(await _keys(on: false, catalogue: true), [('svc-ten', '10 half-days', 12500), ('svc-trial', '5-day pack', 1500)]);
  });

  test('with the session passes off, the till shows no pass', () async {
    expect(await _keys(on: false), isEmpty);
  });
}
