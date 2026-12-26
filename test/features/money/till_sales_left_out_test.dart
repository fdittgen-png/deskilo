// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The line that says how many sales at the till a page leaves out: what it says, when it stays silent, and its way out.
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/features/money/presentation/accounting_export_till_sales.dart';
import 'package:deskilo/features/money/presentation/widgets/till_sales_left_out_section.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

final TillSalesPeriod _december = (workspaceId: 'w', from: DateTime(2026, 12), to: DateTime(2026, 12, 31), issuerSiteId: null);
const TillSalesLeftOut _euro = (currency: 'EUR', sales: 40, salesMinor: 12970, corrections: 0, correctionsMinor: 0);

/// Answers what the test sets, or fails, and keeps what it was asked.
class _Reader implements TillSalesLeftOutReader {
  _Reader(this.answer);

  List<TillSalesLeftOut>? answer;
  final asked = <TillSalesPeriod>[];

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async {
    asked.add(period);
    return answer ?? (throw StateError('no connection'));
  }
}

/// The line on a page ${width} wide, for a person with or without the finances, in a business with or without day reports.
Future<void> _pump(WidgetTester tester, _Reader reader, double width, {bool sees = true, bool days = true}) async {
  tester.view
    ..physicalSize = Size(width, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => Scaffold(body: TillSalesLeftOutSection(period: _december))),
      GoRoute(path: '/till/day', builder: (_, _) => const Scaffold(body: Text('the day reports'))),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        tillSalesLeftOutReaderProvider.overrideWithValue(reader),
        enabledFeatureKeysProvider.overrideWithValue({if (days) 'counterTillSessions'}),
        myPermissionsProvider.overrideWithValue({if (sees) WorkspacePermission.viewFinances}),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
}

void main() {
  const open = ValueKey('till-sales-left-out-days');

  for (final width in [390.0, 1440.0]) {
    group('at ${width.toInt()}', () {
      testWidgets('says the number and the total, and opens the day reports', (tester) async {
        await _pump(tester, _Reader([_euro]), width);
        expect(find.byKey(const ValueKey('till-sales-left-out-reading')), findsOneWidget);
        await tester.pumpAndSettle();
        expect(find.textContaining('40 sales at the till'), findsOneWidget);
        expect(find.textContaining('129.70'), findsOneWidget);
        expect(find.textContaining('correction'), findsNothing);
        await tester.tap(find.byKey(open));
        await tester.pumpAndSettle();
        expect(find.text('the day reports'), findsOneWidget);
      });

      testWidgets('keeps the line without the button where the page is closed to the person', (tester) async {
        await _pump(tester, _Reader([_euro]), width, sees: false);
        await tester.pumpAndSettle();
        expect(find.textContaining('40 sales at the till'), findsOneWidget);
        expect(find.byKey(open), findsNothing);
      });

      testWidgets('keeps the line without the button where the till has no day reports', (tester) async {
        await _pump(tester, _Reader([_euro]), width, days: false);
        expect(find.byType(Text), findsNothing, reason: 'a business without a till hears nothing of a count');
        await tester.pumpAndSettle();
        expect(find.textContaining('40 sales at the till'), findsOneWidget);
        expect(find.byKey(open), findsNothing);
      });

      testWidgets('says that it could not be read, and reads again', (tester) async {
        final reader = _Reader(null);
        await _pump(tester, reader, width);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('till-sales-left-out-unread')), findsOneWidget);
        reader.answer = [_euro];
        await tester.tap(find.byKey(const ValueKey('till-sales-left-out-retry')));
        await tester.pumpAndSettle();
        expect(find.textContaining('40 sales at the till'), findsOneWidget);
      });

      testWidgets('says nothing where nothing was sold', (tester) async {
        await _pump(tester, _Reader(const []), width);
        await tester.pumpAndSettle();
        expect(find.byType(Text), findsNothing);
      });
    });
  }

  testWidgets('one line for each currency, the corrections after the sales', (tester) async {
    await _pump(
      tester,
      _Reader([
        (currency: 'CHF', sales: 1, salesMinor: 500, corrections: 0, correctionsMinor: 0),
        (currency: 'EUR', sales: 2, salesMinor: 1000, corrections: 1, correctionsMinor: 300),
      ]),
      390,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('1 sale at the till'), findsOneWidget);
    expect(find.textContaining(RegExp(r'2 sales at the till.*1 correction at the till, which took back .*3\.00')), findsOneWidget);
  });

  test("the accountant's folder carries the sentence, in the business's language", () async {
    final reader = _Reader([_euro]);
    final said = await tillSalesNote(reader, AppLocalizationsDe(), workspaceId: 'w', year: 2026, formatLocale: 'de');
    expect(said, startsWith('2026\n40 Verkäufe an der Kasse, zusammen 129,70'));
    expect(reader.asked.single, (workspaceId: 'w', from: DateTime(2026), to: DateTime(2026, 12, 31), issuerSiteId: null));
  });

  test('the folder says a count that failed, and has no such file without a sale', () async {
    final l10n = AppLocalizationsEn();
    expect(await tillSalesNote(_Reader(null), l10n, workspaceId: 'w', year: 2026, formatLocale: 'en'), contains(l10n.tillSalesLeftOutUnread));
    expect(await tillSalesNote(_Reader(const []), l10n, workspaceId: 'w', year: 2026, formatLocale: 'en'), isNull);
  });
}
