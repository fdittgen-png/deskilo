// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of an item that is made of others, for the tests of its card and its form: the items of the business, and
// what they are made of as the server keeps it, whose answer can get lost or be a refusal.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_unit_conversions.dart';
import 'package:deskilo/core/demo/data/demo_workspace_units.dart';
import 'package:deskilo/core/ui/app_text_field.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/stock/data/stock_refusals.dart';
import 'package:deskilo/features/stock/domain/item_composition.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_page.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/providers/item_composition_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/stock_items_app.dart';
import 'stock_items_fakes.dart';

/// The item whose page is open.
const wine = 'i-Wine';

const _names = {'i-Sugar': 'Sugar', 'i-Yeast': 'Yeast', 'i-Cup': 'Cup'};

/// A component as the server answers it.
Map<String, Object?> part(String item, String quantity, String unit, {String waste = '0', String? variant, String? label}) => {
  'item_id': item,
  'item_name': _names[item],
  'variant_id': variant,
  'variant_label': label,
  'quantity': quantity,
  'unit': unit,
  'waste_percent': waste,
};

/// A save as it reached the server.
typedef SentComposition = ({String? variant, int expected, String request, List<Map<String, Object?>> parts});

/// What the server keeps of the compositions: one revision after the other, one answer for each request id.
class ServerCompositions implements ItemCompositions {
  ServerCompositions({this.seesStock = true});

  /// Whether the person may see the stock: only then does the answer say how many can be made.
  final bool seesStock;

  /// How many can be made of what is in stock; null: a unit lost its conversion.
  int? enough = 14;

  final _kept = <String?, Map<String, Object?>>{};
  final _answers = <String, (String content, int revision)>{};

  /// Every save that arrived, the refused ones among them.
  final sent = <SentComposition>[];

  /// The answers to this many saves get lost after they were written.
  int lostAnswers = 0;

  /// What the server refuses the next saves with: the detail of the refusal.
  Map<String, Object?>? refusal;

  /// Whether the read fails.
  bool readFails = false;

  /// Somebody writes [parts] for the item or its [variant].
  void write(List<Map<String, Object?>> parts, {String? variant}) => _kept[variant] = {
    'variant_id': variant,
    'revision': (_kept[variant]?['revision'] as int? ?? 0) + 1,
    'valid_from': '2026-12-26',
    'parts': parts,
  };

  @override
  Future<List<ItemComposition>> compositions(String workspaceId, String itemId) async {
    if (readFails) throw TimeoutException('no answer');
    return [
      if (itemId == wine)
        for (final c in _kept.values)
          ItemComposition.fromJson({...c, if (seesStock && (c['parts']! as List).isNotEmpty) 'enough_for': enough}),
    ];
  }

  @override
  Future<int> save(
    String workspaceId, {
    required String itemId,
    required String? variantId,
    required int expectedRevision,
    required String requestId,
    required List<CompositionPartDraft> parts,
  }) async {
    final sentParts = [for (final p in parts) p.toJson()];
    sent.add((variant: variantId, expected: expectedRevision, request: requestId, parts: sentParts));
    try {
      if (refusal case final detail?) throw _error(DkCode.dkg11, detail);
      final content = jsonEncode([itemId, variantId, expectedRevision, sentParts]);
      if (_answers[requestId] case (final first, final revision)?) return first == content ? revision : throw _error(DkCode.dkg07);
      if ((_kept[variantId]?['revision'] ?? 0) != expectedRevision) throw _error(DkCode.dkg10);
      write([for (final p in sentParts) {...p, 'item_name': _names[p['item_id']]}], variant: variantId);
      _answers[requestId] = (content, expectedRevision + 1);
    } on PostgrestException catch (e, stack) {
      throwStockFailure(e, stack);
    }
    if (lostAnswers > 0) {
      lostAnswers--;
      throw TimeoutException('no answer');
    }
    return expectedRevision + 1;
  }

  /// The error of the server with [code] and [detail].
  static PostgrestException _error(String code, [Map<String, Object?>? detail]) =>
      PostgrestException(message: 'refused', code: code, details: detail == null ? null : jsonEncode(detail));
}

/// The items of the business: the wine and what it can be made of.
class _Items extends FakeItemQueries {
  @override
  Future<List<StockItem>> items(String workspaceId) async => [
    const StockItem(id: wine, name: 'Wine', unit: 'l'),
    for (final MapEntry(:key, :value) in _names.entries) StockItem(id: key, name: value, unit: key == 'i-Cup' ? 'piece' : 'kg'),
  ];
}

/// The configuration of the items: what is kept in kg can be named in g; the cup comes in two sizes, and so does the wine when the test says so.
class CompositionConfig extends FakeItemConfig {
  CompositionConfig({this.wineHasSizes = false});

  final bool wineHasSizes;

  /// The variants of a component cannot be read.
  bool variantsFail = false;

  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async {
    // a server takes its time: whoever asked must still be listening
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (itemId == wine) return FakeItemConfig.wine;
    return StockItemConfig(
      itemId: itemId,
      revision: 1,
      stockable: true,
      purchasable: true,
      sellable: true,
      inventoryUnit: itemId == 'i-Cup' ? 'piece' : 'kg',
      tracking: 'none',
      shelfLifeDays: null,
      units: [if (itemId != 'i-Cup') const StockUnitDraft(unit: 'g', factorNum: 1, factorDen: 1000)],
      codes: const [],
    );
  }

  @override
  Future<List<StockVariant>> variants(String workspaceId, String itemId) async {
    if (itemId == 'i-Cup' && variantsFail) throw TimeoutException('no answer');
    return [
      if (itemId == 'i-Cup' || (itemId == wine && wineHasSizes))
        for (final size in ['Small', 'Large'])
          StockVariant(id: '$itemId-$size', values: const {}, priceCents: null, active: true, label: size),
    ];
  }
}

/// Opens the page of the wine at [width], for a person who holds [held]: by default one who may write components without
/// the right to the stock, who has the sheet for them; with that right they are changed in the form for goods.
Future<void> openWine(
  WidgetTester tester,
  double width,
  ServerCompositions server, {
  CompositionConfig? config,
  Set<WorkspacePermission> held = const {WorkspacePermission.viewStock, WorkspacePermission.manageServices},
  bool switchedOn = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1000);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final services = DemoMoney()
    ..services.add(const ServiceItem(id: wine, workspaceId: 'ws-1', name: 'Wine', priceCents: 1250, active: true));
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(money: services),
        stockQueriesProvider.overrideWithValue(_Items()),
        stockConfigCommandsProvider.overrideWithValue(config ?? CompositionConfig()),
        stockRegistryProvider.overrideWithValue(FakeItemRegistry(money: services)),
        stockCodeResolverProvider.overrideWithValue(FakeItemResolver()),
        itemCompositionsProvider.overrideWithValue(server),
        workspaceUnitsProvider.overrideWithValue(DemoWorkspaceUnits()),
        unitConversionsProvider.overrideWithValue(DemoUnitConversions()),
        myPermissionsProvider.overrideWithValue(held),
        enabledFeaturesSyncProvider.overrideWithValue({
          WorkspaceFeature.stockManagement,
          if (switchedOn) WorkspaceFeature.stockRecipes,
        }),
      ],
      child: MaterialApp.router(
        theme: DeskiloTheme.light(animations: false),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: stockItemsRouter(),
      ),
    ),
  );
  await settleStock(tester);
  await openStockItem(tester, wine);
}

/// The card "Made of".
final compositionCard = find.byKey(const ValueKey('stock-item-section-composition'));

/// [words] on the card.
Finder onCard(String words) => find.descendant(of: compositionCard, matching: find.text(words));

/// The field of the form that the server calls [name], with the refusal that stands at it.
Finder compositionField(String name) => find.byWidgetPredicate(
  (w) => w.key == ValueKey('stock-move-$name') || (w is AppTextField && w.fieldKey == name),
  description: 'the field $name',
);

/// Types [text] into the field [name].
Future<void> typeInto(WidgetTester tester, String name, String text) async {
  await tester.ensureVisible(compositionField(name));
  await tester.enterText(find.descendant(of: compositionField(name), matching: find.byType(EditableText)), text);
  await tester.pump();
}

/// What stands in the field [name].
String typedIn(WidgetTester tester, String name) =>
    tester.widget<EditableText>(find.descendant(of: compositionField(name), matching: find.byType(EditableText))).controller.text;

/// Chooses [option] in the field [name].
Future<void> choose(WidgetTester tester, String name, String option) async {
  await tester.ensureVisible(compositionField(name));
  await settleStock(tester);
  await tester.tap(compositionField(name));
  await settleStock(tester);
  await tester.tap(find.text(option).last);
  await settleStock(tester);
}

/// Taps the button [key] of the form.
Future<void> tapInForm(WidgetTester tester, String key) async {
  final button = find.byKey(ValueKey(key));
  await tester.ensureVisible(button);
  await settleStock(tester);
  await tester.tap(button);
  await settleStock(tester);
}

/// Saves the form.
Future<void> saveComposition(WidgetTester tester) => tapInForm(tester, 'item-composition-save');
