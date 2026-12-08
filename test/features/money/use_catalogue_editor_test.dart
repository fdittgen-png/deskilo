// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 P3 -- the catalogue page is the editor of the entries it has an editor for: someone who holds its right opens an
// entry, adds one, stops offering one and offers it again, here; a refusal is said; someone without the right reads only;
// filtered to sessions it is the studio's products page; with the catalogue on, the studio's page is that filtered
// catalogue, and off it is the studio's own list.
import 'package:deskilo/app/catalogue_editors.dart';
import 'package:deskilo/features/money/presentation/catalogue_editor.dart';
import 'package:deskilo/features/money/presentation/screens/use_catalogue_screen.dart';
import 'package:deskilo/features/money/providers/use_catalogue_providers.dart';
import 'package:deskilo/features/sessions/presentation/session_products_screen.dart';
import 'package:deskilo/features/sessions/providers/session_product_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

CatalogueEntry _entry(String id, {bool active = true, String? legacy}) =>
    CatalogueEntry.fromRow({
      'id': id,
      'kind': 'session_pass',
      'unit': legacy == null ? 'session' : 'half_day',
      'name': id,
      'price_minor': 5000,
      'currency': 'EUR',
      'active': active,
      'legacy': legacy == null ? null : {'table': legacy, 'id': id},
      'sessions': 10,
      'validity_rule': 'none',
      'validity_days': null,
      'validity_months': null,
      'share_pct': null,
      'quota': null,
      'quota_period': null,
      'fee_rule': 'price',
    })!;

final _entries = [
  _entry('Ten classes'),
  _entry('Old classes', active: false),
  _entry('Carnet 10', legacy: 'credit_products'),
];

/// An editor that records what it was asked, and refuses when told to.
class _Recorder {
  final opened = <String?>[];
  final offered = <(String, bool)>[];
  String? refusal;

  CatalogueEditor get editor => CatalogueEditor(
    owner: CatalogueOwner.studio,
    mayEdit: (ref) =>
        ref
            .watch(myPermissionsProvider)
            .contains(WorkspacePermission.manageServices) &&
        ref
            .watch(enabledFeaturesSyncProvider)
            .contains(WorkspaceFeature.sessionPasses),
    addLabel: (_) => 'Add a pass',
    open: (context, ref, workspaceId, currency, entry) async =>
        opened.add(entry?.id),
    setActive: (context, ref, workspaceId, entry, {required active}) async {
      offered.add((entry.id, active));
      return refusal;
    },
  );
}

Future<void> _pump(
  WidgetTester tester,
  Widget page, {
  Set<WorkspacePermission> held = const {WorkspacePermission.manageServices},
  Set<WorkspaceFeature>? features,
}) async {
  await pumpApp(
    tester,
    page,
    size: const Size(1440, 900),
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesSyncProvider.overrideWithValue(
        features ?? WorkspaceFeature.values.toSet(),
      ),
      myPermissionsProvider.overrideWithValue(held),
      useCatalogueProvider.overrideWith((ref, ws) async => _entries),
      sessionProductsProvider.overrideWith(
        (ref, ws) async => const <SessionProduct>[],
      ),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'who holds the right opens an entry, adds one, and stops or starts offering it, here',
    (tester) async {
      final r = _Recorder();
      await _pump(tester, UseCatalogueScreen(editor: r.editor));

      await tester.tap(find.byKey(const ValueKey('use-catalogue-add')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('use-catalogue-open-Ten classes')),
      );
      await tester.pumpAndSettle();
      expect(r.opened, [
        null,
        'Ten classes',
      ], reason: 'a new one, then the entry tapped');

      await tester.tap(
        find.byKey(const ValueKey('use-catalogue-retire-Ten classes')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('use-catalogue-restore-Old classes')),
      );
      await tester.tap(
        find.byKey(const ValueKey('use-catalogue-restore-Old classes')),
      );
      await tester.pumpAndSettle();
      expect(r.offered, [('Ten classes', false), ('Old classes', true)]);

      expect(
        find.byKey(const ValueKey('use-catalogue-retire-Carnet 10')),
        findsNothing,
        reason: 'a carnet is still edited on the billing page',
      );
    },
  );

  testWidgets('a refusal is said, and the entry stays as it was', (
    tester,
  ) async {
    final r = _Recorder()..refusal = 'It is sold at the till';
    await _pump(tester, UseCatalogueScreen(editor: r.editor));
    await tester.tap(
      find.byKey(const ValueKey('use-catalogue-retire-Ten classes')),
    );
    await tester.pumpAndSettle();
    expect(find.text('It is sold at the till'), findsOneWidget);
  });

  testWidgets(
    'without the right, or with its feature off, the page only reads',
    (tester) async {
      for (final (held, features) in [
        (const <WorkspacePermission>{}, null),
        (
          const {WorkspacePermission.manageServices},
          {WorkspaceFeature.useCatalogue},
        ),
      ]) {
        final r = _Recorder();
        await _pump(
          tester,
          UseCatalogueScreen(editor: r.editor),
          held: held,
          features: features,
        );
        expect(find.byKey(const ValueKey('use-catalogue-add')), findsNothing);
        expect(
          find.byKey(const ValueKey('use-catalogue-retire-Ten classes')),
          findsNothing,
        );
      }
    },
  );

  testWidgets("filtered to sessions it is the studio's products page", (
    tester,
  ) async {
    await _pump(
      tester,
      UseCatalogueScreen(editor: _Recorder().editor, sessionsOnly: true),
    );
    expect(
      find.byKey(const ValueKey('use-catalogue-open-Ten classes')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('use-catalogue-open-Carnet 10')),
      findsNothing,
    );
    expect(find.text('Passes and memberships'), findsWidgets);
  });

  testWidgets(
    "with the catalogue on the studio's page is the catalogue; off, its own list",
    (tester) async {
      await _pump(tester, const StudioProductsPage());
      expect(find.byType(UseCatalogueScreen), findsOneWidget);
      expect(find.byType(SessionProductsScreen), findsNothing);

      await _pump(
        tester,
        const StudioProductsPage(),
        features: {...WorkspaceFeature.values}
          ..remove(WorkspaceFeature.useCatalogue),
      );
      expect(find.byType(SessionProductsScreen), findsOneWidget);
    },
  );

  testWidgets(
    "the studio's editor opens the studio's own sheet for its entry",
    (tester) async {
      await pumpApp(
        tester,
        UseCatalogueScreen(editor: studioCatalogueEditor),
        size: const Size(1440, 900),
        overrides: [
          ...standardTestOverrides(),
          enabledFeaturesSyncProvider.overrideWithValue(
            WorkspaceFeature.values.toSet(),
          ),
          myPermissionsProvider.overrideWithValue(const {
            WorkspacePermission.manageServices,
          }),
          useCatalogueProvider.overrideWith((ref, ws) async => _entries),
          sessionProductsProvider.overrideWith(
            (ref, ws) async => const [
              SessionProduct(
                id: 'Ten classes',
                kind: SessionProductKind.sessionPass,
                name: 'Ten classes',
                priceMinor: 5000,
                currency: 'EUR',
                sessions: 10,
              ),
            ],
          ),
        ],
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('use-catalogue-open-Ten classes')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('session-product-save')),
        findsOneWidget,
      );
    },
  );
}
