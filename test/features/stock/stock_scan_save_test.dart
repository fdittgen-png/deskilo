// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4646 -- the scanner block of Stock settings follows the settings convention: its Save is offered only when what is
// on the card differs from what this device keeps, and the confirmation names what was saved.
import 'package:deskilo/core/scan/scan_prefs.dart';
import 'package:deskilo/features/stock/presentation/stock_scan_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

class _Store implements ScanPrefsStore {
  ScanPrefs kept = const ScanPrefs();

  @override
  Future<ScanPrefs> read() async => kept;

  @override
  Future<void> write(ScanPrefs prefs) async => kept = prefs;
}

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

bool _saveOffered(WidgetTester tester) =>
    tester
        .widget<FilledButton>(find.byKey(const ValueKey('stock-scan-save')))
        .onPressed !=
    null;

void main() {
  testWidgets(
    'Save waits for a change, and the confirmation names the scanner settings',
    (tester) async {
      final store = _Store();
      await pumpApp(
        tester,
        const Scaffold(body: SingleChildScrollView(child: StockScanSettings())),
        overrides: [
          ...standardTestOverrides(),
          scanPrefsStoreProvider.overrideWithValue(store),
        ],
      );
      await _frames(tester);
      expect(
        _saveOffered(tester),
        isFalse,
        reason: 'nothing changed: nothing to save',
      );

      final interval = find.descendant(
        of: find.byKey(const ValueKey('stock-scan-interval')),
        matching: find.byType(EditableText),
      );
      await tester.enterText(interval, '${store.kept.intervalMs + 10}');
      await _frames(tester);
      expect(_saveOffered(tester), isTrue);

      await tester.enterText(interval, '${store.kept.intervalMs}');
      await _frames(tester);
      expect(
        _saveOffered(tester),
        isFalse,
        reason: 'typed back to what is kept: nothing to save',
      );

      final changed = store.kept.intervalMs + 10;
      await tester.enterText(interval, '$changed');
      await _frames(tester);
      await tester.tap(find.byKey(const ValueKey('stock-scan-save')));
      await _frames(tester);
      expect(store.kept.intervalMs, changed);
      expect(find.text('Scanner settings saved.'), findsOneWidget);
      expect(
        _saveOffered(tester),
        isFalse,
        reason: 'saved: nothing left to save',
      );
    },
  );
}
