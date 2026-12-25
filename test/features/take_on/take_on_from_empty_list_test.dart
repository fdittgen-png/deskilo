// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way from an empty list of customers, suppliers or items to the page that brings them from a file: beside the way
// by hand, whole in every language on a phone and at the desk, and only for whoever may bring that kind.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/screens/suppliers_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/domain/stock_registry.dart';
import 'package:deskilo/features/stock/presentation/stock_items_screen.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;
import '../stock/stock_items_fakes.dart';

typedef _P = WorkspacePermission;

/// One of the three lists: its address, its page, the button of the way by hand, the right to bring its records, and the
/// right to read it alone.
typedef _List = ({String at, Widget page, String kind, String byHand, _P right, Set<_P> reads});

const _lists = <_List>[
  (
    at: Routes.moneyCustomers,
    page: BillingCustomersScreen(),
    kind: 'customers',
    byHand: 'billing-customer-add',
    right: _P.manageBillingCustomers,
    reads: {_P.viewFinances},
  ),
  (
    at: Routes.moneySuppliers,
    page: SuppliersScreen(),
    kind: 'suppliers',
    byHand: 'supplier-add',
    right: _P.managePurchases,
    reads: {_P.viewFinances},
  ),
  (
    at: Routes.stockItems,
    page: StockItemsScreen(),
    kind: 'items',
    byHand: 'stock-items-empty-add',
    right: _P.manageStock,
    reads: {_P.viewStock},
  ),
];

/// The registry of a business without an item.
class _NoItems extends FakeItemRegistry {
  @override
  Future<StockPage<StockRegistryRow>> page(
    String workspaceId, {
    String? placeId,
    bool noHome = false,
    int limit = 50,
    StockCursor? after,
  }) async => const StockPage(rows: [], complete: true);
}

/// Opens [list], which is empty, for whoever holds [held], in the app's look.
Future<void> _open(
  WidgetTester tester,
  _List list, {
  required Size size,
  required Set<_P> held,
  Set<WorkspaceFeature>? features,
  Locale locale = const Locale('en'),
  List<Supplier> suppliers = const [],
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: list.at,
    routes: [
      GoRoute(path: list.at, builder: (_, _) => list.page),
      GoRoute(
        path: Routes.takeOn,
        builder: (_, state) => Scaffold(appBar: AppBar(), body: Text('opened ${state.uri}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      // a scope of its own for each language: the page before leaves nothing behind
      key: UniqueKey(),
      overrides: [
        ...standardTestOverrides(),
        enabledFeaturesSyncProvider.overrideWithValue(features ?? WorkspaceFeature.values.toSet()),
        myPermissionsProvider.overrideWithValue(held),
        billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
        suppliersProvider.overrideWith((ref, id) async => suppliers),
        stockRegistryProvider.overrideWithValue(_NoItems()),
        stockQueriesProvider.overrideWithValue(FakeItemQueries()),
        stockConfigCommandsProvider.overrideWithValue(FakeItemConfig()),
        stockCodeResolverProvider.overrideWithValue(FakeItemResolver()),
        stockPlaceConfigsProvider.overrideWith((ref, id) async => const <StockPlaceConfig>[]),
      ],
      child: MaterialApp.router(
        theme: DeskiloTheme.light(animations: false),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The way to the files on the list of [list].
Finder _fromFile(_List list) => find.byKey(ValueKey('from-file-${list.kind}'));

/// The texts of the buttons [of] that are not painted whole, or with a word broken over two lines.
List<String> _cut(Iterable<Finder> of) => [
  for (final button in of)
    for (final box
        in find
            .descendant(of: button, matching: find.byType(RichText))
            .evaluate()
            .map((e) => e.renderObject)
            .whereType<RenderParagraph>())
      if (box.didExceedMaxLines || _breaksAWord(box)) box.text.toPlainText(),
];

/// Whether a word of [box] stands on two lines.
bool _breaksAWord(RenderParagraph box) => [
  for (final word in RegExp(r'\S+').allMatches(box.text.toPlainText()))
    {
      for (final part in box.getBoxesForSelection(TextSelection(baseOffset: word.start, extentOffset: word.end)))
        part.top.round(),
    }.length,
].any((lines) => lines > 1);

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await loadRealFonts();
    // the languages other than English are fetched on demand
    for (final locale in AppLocalizations.supportedLocales) {
      await AppLocalizations.delegate.load(locale);
    }
  });

  for (final list in _lists) {
    for (final size in const [Size(390, 844), Size(1440, 900)]) {
      testWidgets('${size.width.toInt()}: the empty list of ${list.kind} offers both ways, whole in every language', (
        tester,
      ) async {
        for (final locale in AppLocalizations.supportedLocales) {
          final words = await AppLocalizations.delegate.load(locale);
          await _open(tester, list, size: size, held: {...list.reads, list.right}, locale: locale);
          final byHand = find.byKey(ValueKey(list.byHand));
          expect(byHand.hitTestable(), findsOneWidget, reason: '$locale');
          expect(_fromFile(list).hitTestable(), findsOneWidget, reason: '$locale');
          expect(tester.widget(_fromFile(list)), isA<OutlinedButton>(), reason: 'the way by hand stays the main one');
          expect(
            find.descendant(of: _fromFile(list), matching: find.text(words.featureDataTakeOnTitle)),
            findsOneWidget,
          );
          expect(_cut([byHand, _fromFile(list)]), isEmpty, reason: '$locale');
          expect(tester.takeException(), isNull, reason: '$locale');
        }
      });

      testWidgets('${size.width.toInt()}: the button opens the page at ${list.kind}, and Back leads to the list', (
        tester,
      ) async {
        await _open(tester, list, size: size, held: {...list.reads, list.right});
        await tester.tap(_fromFile(list));
        await tester.pumpAndSettle();
        expect(find.text('opened ${Routes.takeOn}?kind=${list.kind}'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(_fromFile(list), findsOneWidget);
      });

      testWidgets('${size.width.toInt()}: no way to a file for ${list.kind} without the right or the function', (
        tester,
      ) async {
        await _open(tester, list, size: size, held: list.reads);
        expect(_fromFile(list), findsNothing);
        await _open(
          tester,
          list,
          size: size,
          held: {...list.reads, list.right},
          features: WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.dataTakeOn),
        );
        expect(_fromFile(list), findsNothing);
        expect(find.byKey(ValueKey(list.byHand)), findsOneWidget);
      });
    }
  }

  testWidgets('a search that finds no supplier is no empty list', (tester) async {
    await _open(
      tester,
      _lists[1],
      size: const Size(390, 844),
      held: {_P.viewFinances, _P.managePurchases},
      suppliers: const [Supplier(id: 's1', number: 'S-7', name: 'Papier AG')],
    );
    await tester.enterText(find.byKey(const ValueKey('suppliers-search')), 'nobody');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('supplier-s1')), findsNothing);
    expect(_fromFile(_lists[1]), findsNothing);
  });
}
