// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of an item's supplier articles for a test: the Demo's stock behind it, every save written down, and a server
// that can refuse a save or lose its answer.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/features/money/domain/supplier_contact.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart' show businessChargesVatProvider;
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_drafts.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/presentation/stock_mapping_editor.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// One save of an article as the server is sent it.
typedef SentArticle = ({Map<String, Object?> body, String? id, int? revision});

/// The Demo's stock settings, with what was sent to them.
class RecordedArticles extends DemoStockConfigCommands {
  RecordedArticles() : super('ws-1');

  final sent = <SentArticle>[];

  /// What the next save is refused with; nothing is saved then.
  Exception? refuseWith;

  /// Whether the answer of the next save is lost after it was saved.
  bool loseAnswer = false;

  @override
  Future<StockSaved> saveMapping(
    String workspaceId, {
    required SupplierMappingDraft mapping,
    required String requestId,
    String? mappingId,
    int? expectedRevision,
  }) async {
    sent.add((body: mapping.toJson(), id: mappingId, revision: expectedRevision));
    if (refuseWith case final refused?) {
      refuseWith = null;
      throw refused;
    }
    final saved = await super.saveMapping(
      workspaceId,
      mapping: mapping,
      requestId: requestId,
      mappingId: mappingId,
      expectedRevision: expectedRevision,
    );
    if (loseAnswer) {
      loseAnswer = false;
      throw TimeoutException('no answer');
    }
    return saved;
  }

  /// The article [id] as it is kept now.
  Future<SupplierItemMapping> kept(String id) async => (await mappings('ws-1')).singleWhere((m) => m.id == id);
}

/// Opens the articles of the mugs over [config]; [suppliers] answers what a supplier's orders are placed in, [chargesVat] whether the
/// business is registered for VAT.
Future<void> openArticles(
  WidgetTester tester,
  RecordedArticles config, {
  SupplierContactRepository? suppliers,
  Size size = const Size(390, 844),
  Locale? locale,
  double textScale = 1,
  bool chargesVat = true,
}) async {
  await pumpApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () => showStockMappings(context, workspaceId: 'ws-1', itemId: 'demo-item-mugs', itemName: 'Mugs'),
        child: const Text('open'),
      ),
    ),
    size: size,
    locale: locale,
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(supplierContacts: suppliers),
      businessChargesVatProvider.overrideWithValue(chargesVat),
      stockConfigCommandsProvider.overrideWithValue(config),
      enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.stockManagement}),
    ],
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// The control with the key [key], brought into view and tapped.
Future<void> tapArticle(WidgetTester tester, String key) async {
  final control = find.byKey(ValueKey(key));
  await tester.ensureVisible(control);
  await tester.pumpAndSettle();
  await tester.tap(control);
  await tester.pumpAndSettle();
}

/// Chooses the supplier [name] in the open form.
Future<void> chooseSupplier(WidgetTester tester, String name) async {
  await tapArticle(tester, 'stock-mapping-supplier');
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

/// Types [text] into the field [key] of the open form.
Future<void> typeArticle(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.enterText(find.byKey(ValueKey(key)), text);
  await tester.pump();
}
