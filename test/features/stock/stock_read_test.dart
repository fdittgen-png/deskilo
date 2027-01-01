// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5851 -- a stock page whose refresh failed shows the failure beside what somebody is typing, and says when it is read.
import 'package:deskilo/features/stock/presentation/stock_read_failed.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final fills in [true, false]) {
    testWidgets('a refresh that failed keeps what was typed in a ${fills ? 'page' : 'section'}', (tester) async {
      var fails = false;
      final stock = FutureProvider<int>((ref) async => fails ? throw StateError('no answer') : 1);
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => StockRead<int>(
                  keyName: 'stock-opening',
                  fills: fills,
                  value: ref.watch(stock),
                  onRetry: () => ref.invalidate(stock),
                  data: (_) => const TextField(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.enterText(find.byType(TextField), '12');
      final reads = ProviderScope.containerOf(tester.element(find.byType(TextField)));
      fails = true;
      reads.invalidate(stock);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('stock-opening-failed')), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      fails = false;
      await tester.tap(find.byKey(const ValueKey('stock-opening-retry')));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('stock-opening-failed')), findsNothing);
      expect(find.text('12'), findsOneWidget);
    });
  }
}
