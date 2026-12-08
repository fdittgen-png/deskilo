// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 P4 -- every pass a till key: who manages billing names, on the catalogue page, the till item that sells a carnet or
// a day package; the entry then says it; one item sells one pass, and a refusal is said; without the right, or with the
// counter off, nothing is offered; a studio product, a share or a guest pass takes no till key here.
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/screens/use_catalogue_screen.dart';
import 'package:deskilo/features/money/providers/money_providers.dart'
    show allServicesProvider;
import 'package:deskilo/features/money/providers/use_catalogue_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

CatalogueEntry _entry(String id, String? legacy) => CatalogueEntry.fromRow({
  'id': id,
  'kind': 'session_pass',
  'unit': legacy == null ? 'session' : 'half_day',
  'name': id,
  'price_minor': 15000,
  'currency': 'EUR',
  'active': true,
  'legacy': legacy == null ? null : {'table': legacy, 'id': id},
  'sessions': 10,
  'validity_rule': 'none',
  'fee_rule': 'price',
})!;

const _items = [
  ServiceItem(
    id: 'i-1',
    workspaceId: 'ws',
    name: 'Carnet at the counter',
    priceCents: 15000,
    active: true,
  ),
  ServiceItem(
    id: 'i-2',
    workspaceId: 'ws',
    name: 'Five days at the counter',
    priceCents: 9000,
    active: true,
  ),
];

Future<InMemoryUseCatalogue> _pump(
  WidgetTester tester, {
  Set<WorkspacePermission> held = const {WorkspacePermission.manageBilling},
  bool counter = true,
}) async {
  final repo = InMemoryUseCatalogue(
    entries: {
      // the workspace the standard overrides select
      'ws-1': [
        _entry('Carnet 10', 'credit_products'),
        _entry('Five days', 'packages').withTillItem('i-2'),
        _entry('Ten classes', null),
      ],
    },
  );
  await pumpApp(
    tester,
    const UseCatalogueScreen(),
    size: const Size(390, 844),
    overrides: [
      ...standardTestOverrides(useCatalogue: repo),
      enabledFeaturesSyncProvider.overrideWithValue(
        {...WorkspaceFeature.values}..removeWhere(
          (f) => !counter && f == WorkspaceFeature.counterReceipts,
        ),
      ),
      myPermissionsProvider.overrideWithValue(held),
      allServicesProvider.overrideWith((ref) async => _items),
    ],
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets(
    'who manages billing names the till item that sells a carnet, and the entry says it',
    (tester) async {
      await _pump(tester);
      expect(
        find.textContaining('Sold at the till as Five days at the counter'),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('use-catalogue-till-Carnet 10')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('use-catalogue-till-item')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Carnet at the counter').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('use-catalogue-till-save')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Sold at the till as Carnet at the counter'),
        findsOneWidget,
      );
    },
  );

  testWidgets('one till item sells one pass: the refusal is said', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(
      find.byKey(const ValueKey('use-catalogue-till-Carnet 10')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('use-catalogue-till-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Five days at the counter').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('use-catalogue-till-save')));
    await tester.pumpAndSettle();
    expect(
      find.text('That till item already sells another pass.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'a studio product takes no till key here; without the right or the counter nothing is offered',
    (tester) async {
      await _pump(tester);
      expect(
        find.byKey(const ValueKey('use-catalogue-till-Ten classes')),
        findsNothing,
      );
      for (final (held, counter) in [
        (const <WorkspacePermission>{}, true),
        (const {WorkspacePermission.manageBilling}, false),
      ]) {
        await _pump(tester, held: held, counter: counter);
        expect(
          find.byKey(const ValueKey('use-catalogue-till-Carnet 10')),
          findsNothing,
        );
      }
    },
  );
}
