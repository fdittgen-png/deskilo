// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The legend of the seats on a small phone with doubled letters: its longest word takes a second line, nothing runs out of
// the page.
import 'package:deskilo/features/reservations/presentation/widgets/seat_legend.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('every word stays inside the page in ${locale.languageCode}', (tester) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: const Scaffold(body: SeatLegend()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final word in tester.renderObjectList<RenderBox>(
        find.descendant(of: find.byType(SeatLegend), matching: find.byType(Text)),
      )) {
        expect(word.localToGlobal(Offset(word.size.width, 0)).dx, lessThanOrEqualTo(320));
      }
    });
  }
}
