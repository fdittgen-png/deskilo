// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The supplier items open on the tap: the title and the places of the rows stand while the articles are read, never a bare
// spinner or "none"; a read that fails says so in the sheet and Try again reads it again.
import 'dart:async';

import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart';
import 'package:deskilo/core/realtime/saved_to.dart';
import 'package:deskilo/core/ui/kit/skeleton.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/presentation/stock_mapping_editor.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _slow = Duration(seconds: 10);

/// The Demo's stock settings, whose supplier articles take [_slow] and run out of time while [stopped].
class _SlowConfig extends DemoStockConfigCommands {
  _SlowConfig() : super('ws-1');

  /// How long the articles take.
  Duration wait = _slow;
  int calls = 0;
  bool stopped = false;

  @override
  Future<List<SupplierItemMapping>> mappings(String workspaceId) async {
    calls++;
    await Future<void>.delayed(wait);
    if (stopped) throw TimeoutException('no answer');
    return super.mappings(workspaceId);
  }
}

Future<void> _open(WidgetTester tester, _SlowConfig config) async {
  await pumpApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () => showStockMappings(context, workspaceId: 'ws-1', itemId: 'demo-item-mugs', itemName: 'Mugs'),
        child: const Text('open'),
      ),
    ),
    size: const Size(390, 844),
    overrides: [
      stockConfigCommandsProvider.overrideWithValue(config),
      enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.stockManagement}),
      invalidationLookupProvider.overrideWithValue(invalidationFor),
    ],
  );
  await tester.tap(find.text('open'));
  await tester.pump();
}

/// Enough frames for an answer to reach the page; a progress line never settles.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Whether the button that adds an article can be pressed.
bool _mayAdd(WidgetTester tester) => tester.widget<TextButton>(find.byKey(const ValueKey('stock-mapping-add'))).enabled;

final _row = find.byKey(const ValueKey('stock-mapping-demo-map-1'));

void main() {
  testWidgets('the title and the rows to come stand in the first frame', (tester) async {
    await _open(tester, _SlowConfig());
    expect(find.text(_en.stockMappingsTitle('Mugs')), findsOneWidget);
    expect(find.byType(SkeletonLine), findsWidgets);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(_en.stockMappingNone), findsNothing);
    await tester.pump(_slow);
    await tester.pumpAndSettle();
    expect(_row, findsOneWidget);
    expect(find.byType(SkeletonLine), findsNothing);
  });

  testWidgets('a read that took too long says so, and Try again reads it again', (tester) async {
    final config = _SlowConfig()..stopped = true;
    await _open(tester, config);
    await tester.pump(_slow);
    await tester.pumpAndSettle();
    expect(find.text(_en.stockMappingsTitle('Mugs')), findsOneWidget);
    expect(find.text(_en.readStateTooLong), findsOneWidget);
    config.stopped = false;
    await tester.tap(find.text(_en.commonRetry));
    await tester.pump(_slow);
    await tester.pumpAndSettle();
    expect(_row, findsOneWidget);
    expect(config.calls, 2);
  });

  testWidgets('a saved article is in the list when its form closes', (tester) async {
    final config = _SlowConfig()..wait = const Duration(milliseconds: 1500);
    await _open(tester, config);
    await tester.pump(config.wait);
    await tester.pumpAndSettle();
    await tester.tap(_row);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('stock-mapping-article')), 'A-NEW');
    await tester.tap(find.byKey(const ValueKey('stock-mapping-save')));
    await _frames(tester);
    // saved, and the list is still being read: the form stays
    expect(find.byKey(const ValueKey('stock-mapping-article')), findsOneWidget);
    await tester.pump(config.wait);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stock-mapping-article')), findsNothing);
    expect(find.descendant(of: _row, matching: find.textContaining('A-NEW')), findsOneWidget);
    expect(_mayAdd(tester), isTrue);
  });

  testWidgets('a list read slower than the form waits says it is reading, and opens no article of before', (tester) async {
    final config = _SlowConfig()..wait = Duration.zero;
    await _open(tester, config);
    await tester.pumpAndSettle();
    await tester.tap(_row);
    await tester.pumpAndSettle();
    config.wait = _slow;
    await tester.enterText(find.byKey(const ValueKey('stock-mapping-article')), 'A-NEW');
    await tester.tap(find.byKey(const ValueKey('stock-mapping-save')));
    await _frames(tester);
    await tester.pump(savedReadsWait);
    await _frames(tester);
    expect(find.byKey(const ValueKey('stock-mapping-article')), findsNothing);
    expect(find.byKey(const ValueKey('read-refreshing')), findsOneWidget);
    expect(_mayAdd(tester), isFalse);
    expect(tester.widget<ListTile>(_row).onTap, isNull);
    await tester.pump(_slow);
    await tester.pumpAndSettle();
    expect(find.textContaining('A-NEW'), findsOneWidget);
    expect(_mayAdd(tester), isTrue);
  });
}
