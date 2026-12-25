// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page "Bring data from a file": who sees which kinds, the template a person gets, and the files brought so far.
import 'dart:typed_data';

import 'package:deskilo/app/master_data/master_data_page.dart';
import 'package:deskilo/app/route_access.dart';
import 'package:deskilo/app/routes/take_on_routes.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:deskilo/features/take_on/data/in_memory_take_on_repository.dart';
import 'package:deskilo/features/take_on/domain/read_take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_failure.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/presentation/take_on_screen.dart';
import 'package:deskilo/features/take_on/presentation/take_on_texts.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_xlsx/deskilo_xlsx.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

typedef _P = WorkspacePermission;

final _en = AppLocalizationsEn();
final _all = WorkspaceFeature.values.toSet();
const _phone = Size(390, 844);
const _desk = Size(1440, 900);

/// The file a business brought, as the list of files tells it.
TakeOnBatch _batch(String name) => TakeOnBatch(
  id: name,
  kind: TakeOnKind.customers,
  fileName: name,
  state: TakeOnState.applied,
  counts: const TakeOnCounts(rows: 1200, accepted: 1180, refused: 15, known: 5),
  broughtAt: DateTime.utc(2026, 12, 20, 9),
);

/// The files of a business as they are set, or a server that is not reached while [batches] is null.
class _Files extends InMemoryTakeOnRepository {
  _Files(this.files);

  List<TakeOnBatch>? files;

  @override
  Future<List<TakeOnBatch>> batches(String workspaceId) async => files ?? (throw const TakeOnNotReached(TransportFailure('gone')));
}

/// Whoever holds [permissions] in a business with [features].
class _Person extends Fake implements AccessContext {
  _Person(this.permissions, this.features);

  final Set<WorkspaceFeature> features;

  @override
  final Set<WorkspacePermission> permissions;

  @override
  Set<WorkspaceFeature> get enabledFeatures => features;

  @override
  bool featureEnabled(WorkspaceFeature feature) => features.contains(feature);
}

/// Opens [at] for whoever holds [held], and answers the files that are saved.
Future<List<({String name, Uint8List bytes})>> _open(
  WidgetTester tester, {
  required Set<WorkspacePermission> held,
  Set<WorkspaceFeature>? features,
  Size size = _phone,
  String at = Routes.takeOn,
  _Files? files,
}) async {
  final saved = <({String name, Uint8List bytes})>[];
  await pumpApp(
    tester,
    null,
    size: size,
    router: GoRouter(
      initialLocation: at,
      routes: [
        GoRoute(
          path: Routes.takeOn,
          builder: (_, state) =>
              TakeOnScreen(inSight: TakeOnKind.values.asNameMap()[state.uri.queryParameters[Routes.takeOnKindQuery]]),
        ),
        GoRoute(path: Routes.settingsMasterData, builder: (_, _) => const MasterDataPage()),
      ],
    ),
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesSyncProvider.overrideWithValue(features ?? _all),
      myPermissionsProvider.overrideWithValue(held),
      takeOnRepositoryProvider.overrideWithValue(files ?? _Files([])),
      workspaceUnitListProvider('ws-1').overrideWith((ref) async => builtInUnits),
      fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
      typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
        saved.add((name: fileName, bytes: bytes));
        return SavedFile(fileName);
      }),
    ],
  );
  await tester.pumpAndSettle();
  return saved;
}

/// The kinds that have a card on the page.
Set<TakeOnKind> _cards(WidgetTester tester) => {
  for (final kind in TakeOnKind.values)
    if (find.byKey(ValueKey('take-on-kind-${kind.wire}')).evaluate().isNotEmpty) kind,
};

void main() {
  for (final size in [_phone, _desk]) {
    testWidgets('${size.width}: the page opens at the card of the kind it was asked for', (tester) async {
      Finder card(TakeOnKind kind) => find.byKey(ValueKey('take-on-kind-${kind.wire}'));
      double scrolled() => tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;
      final screen = Offset.zero & size;

      await _open(tester, held: _P.values.toSet(), size: size, at: Routes.takeOnOf(TakeOnKind.customers.wire));
      expect(scrolled(), 0, reason: 'the card is in sight without scrolling');
      await tester.pumpWidget(const SizedBox.shrink());
      await _open(tester, held: _P.values.toSet(), size: size, at: Routes.takeOnOf(TakeOnKind.items.wire));
      final items = tester.getRect(card(TakeOnKind.items));
      expect((screen.contains(items.topLeft), items.bottom <= screen.bottom), (true, true));
      if (size == _phone) expect(card(TakeOnKind.customers).hitTestable(), findsNothing);

      // an address with a kind the app does not know is the page itself
      await tester.pumpWidget(const SizedBox.shrink());
      await _open(tester, held: _P.values.toSet(), size: size, at: Routes.takeOnOf('cars'));
      expect(_cards(tester), TakeOnKind.values.toSet());
      expect(scrolled(), 0);
    });
  }

  for (final size in [_phone, _desk]) {
    testWidgets('${size.width}: the right for customers alone offers customers alone, with a template the app reads', (
      tester,
    ) async {
      final saved = await _open(tester, held: {_P.manageBillingCustomers}, size: size);
      expect(_cards(tester), {TakeOnKind.customers});
      expect(find.text(_en.takeOnFilesNone), findsOneWidget);

      await tester.tap(find.text(_en.takeOnTemplateGet));
      await tester.pumpAndSettle();
      final file = saved.single;
      expect(file.name, endsWith('.xlsx'));
      final words = await takeOnWords(_en, locale: 'en', units: builtInUnits);
      // the template as it is holds no line; the person types one below what stands there
      final filled = buildXlsx([
        XlsxSheet(
          name: 'filled',
          rows: [
            for (final row in readXlsx(file.bytes).rows) [for (final cell in row.cells.values) cell.text],
            ['1001', 'Atelier Martin'],
          ],
        ),
      ]);
      final read = readTakeOnFile(TakeOnKind.customers, file.name, filled, words);
      expect(read.kind, TakeOnKind.customers);
      expect(read.lines.single.values, {'key': '1001', 'company': 'Atelier Martin'});
    });

    testWidgets('${size.width}: the row on the Master data page is there for whoever may bring a kind', (tester) async {
      await _open(tester, held: {_P.manageStock}, size: size, at: Routes.settingsMasterData);
      await tester.tap(find.byKey(const ValueKey('master-data-take-on')));
      await tester.pumpAndSettle();
      expect(find.byType(TakeOnScreen), findsOneWidget);
      expect(_cards(tester), {TakeOnKind.items});
    });
  }

  testWidgets('every right offers the four kinds in the order they are brought, two beside each other on the desk', (
    tester,
  ) async {
    await _open(tester, held: _P.values.toSet(), size: _desk);
    expect(_cards(tester), TakeOnKind.values.toSet());
    final [customers, suppliers, items, stock] = [
      for (final kind in TakeOnKind.values) tester.getTopLeft(find.byKey(ValueKey('take-on-kind-${kind.wire}'))),
    ];
    expect((customers.dy, items.dy), (suppliers.dy, stock.dy));
    expect(customers.dx < suppliers.dx && customers.dy < items.dy, isTrue);
    // the help symbol leads to the section about files, not to the one about all lists
    expect(tester.widget<HelpDot>(find.byType(HelpDot)).anchor, MoneyHelpAnchor.moneyFromFile);
  });

  testWidgets('no right, or the function switched off: no row', (tester) async {
    await _open(tester, held: {_P.viewStock}, at: Routes.settingsMasterData);
    expect(find.byKey(const ValueKey('master-data-take-on')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _open(
      tester,
      held: _P.values.toSet(),
      features: {..._all}..remove(WorkspaceFeature.dataTakeOn),
      at: Routes.settingsMasterData,
    );
    expect(find.byKey(const ValueKey('master-data-take-on')), findsNothing);
  });

  test('the address lets in whoever may bring a kind, and nobody while the function is off', () {
    final off = {..._all}..remove(WorkspaceFeature.dataTakeOn);
    RouteRefusal? asked(Set<WorkspacePermission> held, Set<WorkspaceFeature> on) =>
        takeOnAccess.refusalFor(_Person(held, on));
    expect(asked({_P.manageBillingCustomers}, _all), isNull);
    expect(asked({_P.managePurchases}, _all), isNull);
    expect(asked({_P.manageStock}, _all), isNull);
    // the opening stock asks for the approval as well, and that alone brings nothing
    expect(asked({_P.approveStockAdjustments}, _all), RouteRefusal.notOpen);
    expect(asked({_P.viewStock, _P.viewFinances}, _all), RouteRefusal.notOpen);
    expect(asked(_P.values.toSet(), off), RouteRefusal.switchedOff);
  });

  testWidgets('the files stand in the order of the list, each with its result', (tester) async {
    await _open(tester, held: {_P.manageBillingCustomers}, files: _Files([_batch('new.xlsx'), _batch('old.csv')]));
    expect(find.text('1,180 added, 15 refused, 5 were there already'), findsNWidgets(2));
    expect(tester.getTopLeft(find.text('new.xlsx')).dy, lessThan(tester.getTopLeft(find.text('old.csv')).dy));
    expect(find.text(_en.takeOnFilesNone), findsNothing);
  });

  testWidgets('a list that could not be read says so and is read again', (tester) async {
    final files = _Files(null);
    await _open(tester, held: {_P.manageBillingCustomers}, files: files);
    expect(find.text(_en.takeOnFilesNone), findsNothing, reason: 'a read that failed is not an empty list');
    files.files = [_batch('back.xlsx')];
    await tester.ensureVisible(find.byKey(const ValueKey('take-on-files-retry')));
    await tester.tap(find.byKey(const ValueKey('take-on-files-retry')));
    await tester.pumpAndSettle();
    expect(find.text('back.xlsx'), findsOneWidget);
  });
}
