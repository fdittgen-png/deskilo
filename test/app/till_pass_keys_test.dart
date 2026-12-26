// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4578 -- the studio's passes at the till, as the app composes them (tillPassKeysFromApp): each active session product
// that names an active till catalogue item is a key of that item, named by the product and priced as the item; an
// archived product, one with no item, or one whose item is no longer sold is not; nothing while the passes are off.
import 'package:deskilo/app/till_wiring.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show servicesProvider;
import 'package:deskilo/features/money/providers/till_providers.dart';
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

Future<List<(String, String, int?)>> _keys({required bool on}) async {
  final c = ProviderContainer(
    overrides: [
      tillPassKeysFromApp,
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.standaloneInvoicing,
        WorkspaceFeature.invoiceCreditNotes,
        WorkspaceFeature.sessions,
        if (on) WorkspaceFeature.sessionPasses,
      }),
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
  return [for (final k in c.read(tillPassKeysProvider('ws-1'))) (k.id, k.name, k.grossMinor)];
}

void main() {
  test(
    'each active product with an active till item is a key of that item, named by the product and priced as the item',
    () async {
      expect(await _keys(on: true), [('svc-ten', 'Ten classes', 12500), ('svc-trial', 'Trial', 1500)]);
    },
  );

  test('with the session passes off, the till shows no pass', () async {
    expect(await _keys(on: false), isEmpty);
  });
}
