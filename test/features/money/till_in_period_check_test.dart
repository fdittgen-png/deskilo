// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The till in the period check: a day nobody closed is named with its till, its number and its sum, a session over
// midnight explains its two days, and the count beside it is the one of the books, or the old one on an older server.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/data/supabase_till_sales_left_out.dart';
import 'package:deskilo/features/money/domain/period_check.dart';
import 'package:deskilo/features/money/presentation/widgets/period_check_words.dart';
import 'package:deskilo/features/money/presentation/widgets/till_sales_left_out_section.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The two findings as the server writes them.
final _open = PeriodCheckFinding.read(const {
  'reason': 'till_day_open', 'day': '2026-12-12', 'till': 'Front counter', 'count': 7, 'currency': 'EUR', 'total_cents': 12970,
});
final _midnight = PeriodCheckFinding.read(const {
  'reason': 'till_day_other_date', 'number': 'Z-31', 'day': '2026-01-31', 'close_day': '2026-02-01',
});

final TillSalesPeriod _december = (workspaceId: 'w', from: DateTime(2026, 12), to: DateTime(2026, 12, 31), issuerSiteId: 's');

/// Counts one sale of one euro, and remembers that it was asked.
class _Counts implements TillSalesLeftOutReader {
  _Counts(this.sales);
  final int sales;

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async => [
    (currency: 'EUR', sales: sales, salesMinor: 100, corrections: 0, correctionsMinor: 0),
  ];
}

/// The reader of the books on a server that answers the functions in [known], and the functions it was asked for.
({SupabaseTillSalesLeftOut reader, SupabaseTillSalesLeftOut returns, List<String> asked}) _server(Set<String> known, {int refusal = 404, String code = PgCode.pgrstFunctionNotFound}) {
  final asked = <String>[];
  final client = SupabaseClient(
    'http://localhost', 'key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      final name = request.url.pathSegments.last;
      asked.add(name);
      const type = {'content-type': 'application/json'};
      return known.contains(name)
          ? http.Response(jsonEncode([
              {'currency': 'EUR', 'sale_count': 3, 'sale_minor': 900, 'correction_count': 0, 'correction_minor': 0},
            ]), 200, headers: type, request: request)
          : http.Response(jsonEncode({'code': code, 'message': 'no'}), refusal, headers: type, request: request);
    }),
  );
  final returns = SupabaseTillSalesLeftOut(client);
  return (reader: returns.ofBooks, returns: returns, asked: asked);
}

void main() {
  for (final width in [390.0, 1440.0]) {
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets('$locale at $width: both lines are said whole', (tester) async {
        tester.view
          ..physicalSize = Size(width, 900)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              locale: locale,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: Builder(
                  builder: (context) => Column(
                    children: [
                      for (final f in [_open, _midnight])
                        Text(periodCheckLine(AppLocalizations.of(context)!, appFormatOf(context), f).text),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.textContaining('Front counter'), findsOneWidget);
        expect(find.textContaining(RegExp('129[.,]70')), findsOneWidget);
        expect(find.textContaining('Z-31'), findsOneWidget);
        expect(find.text(lookupAppLocalizations(locale).periodCheckUnknown), findsNothing);
      });
    }
  }

  test('a day not closed is a difference this build understands; without its day it is not', () {
    expect((_open.reason, _open.documents, _open.amountCents), (PeriodCheckReason.tillDayOpen, 7, 12970));
    expect(_midnight.closeDay, DateTime.parse('2026-02-01'));
  });

  testWidgets('money left on money in transit is named with its reason, its sum and the way it went', (tester) async {
    PeriodCheckFinding transit(Map<String, Object?> more) =>
        PeriodCheckFinding.read({'reason': 'till_in_transit', 'currency': 'EUR', ...more});
    late List<PeriodCheckLine> lines;
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(builder: (context) {
          lines = [
            for (final f in [
              transit(const {'cash_reason': 'withdrawal', 'name': "Owner's withdrawal", 'total_cents': 30000}),
              transit(const {'cash_reason': 'change', 'total_cents': -700}),
              transit(const {'waiting': 'cash_deposit', 'total_cents': 5000}),
              transit(const {'waiting': 'supplier_bill', 'total_cents': 3500}),
              transit(const {'total_cents': 5000}),
            ])
              periodCheckLine(AppLocalizations.of(context)!, appFormatOf(context), f),
          ];
          return const SizedBox();
        }),
      ),
    ));
    await tester.pump();
    final l = AppLocalizationsEn();
    expect(lines[0].text, allOf(startsWith("Owner's withdrawal: "), contains('300.00'), contains('from the drawer')));
    expect((lines[0].why, lines[0].path), (l.periodCheckTillTransitReasonHelp, Routes.tillCashReasons));
    expect(lines[1].text, allOf(startsWith(l.tillCashReasonChange), contains('7.00'), contains('put into the drawer')));
    expect(lines[2].text, startsWith(l.bookQualifierCashDeposit));
    expect((lines[2].why, lines[2].path), (l.periodCheckTillTransitDepositHelp, Routes.moneyBankToMatch));
    expect((lines[3].why, lines[3].path), (l.periodCheckTillTransitBillHelp, Routes.tillBills));
    expect(lines[4].text, l.periodCheckUnknown);
  });

  testWidgets('card takings the bank has not paid are named with their days, their sum and the way to the movements', (tester) async {
    PeriodCheckFinding cards(Map<String, Object?> more) =>
        PeriodCheckFinding.read({'reason': 'till_cards_unpaid', 'currency': 'EUR', 'days': 10, 'total_cents': 73000, ...more});
    late List<PeriodCheckLine> lines;
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(builder: (context) {
          lines = [
            for (final f in [
              cards(const {'day': '2026-11-14', 'last_day': '2026-11-15', 'count': 2}),
              cards(const {'day': '2026-11-14', 'last_day': '2026-11-14', 'count': 1}),
              cards(const {'count': 1}),
              cards(const {'reason': 'a_reason_of_next_year'}),
            ])
              periodCheckLine(AppLocalizations.of(context)!, appFormatOf(context), f),
          ];
          return const SizedBox();
        }),
      ),
    ));
    await tester.pump();
    expect(lines[0].text, allOf(contains('730.00'), contains('14'), contains('15'), contains('2 days')));
    expect(lines[0].why, contains('10 days'));
    expect(lines[0].path, Routes.moneyBankToMatch);
    expect(lines[1].text, allOf(contains('730.00'), isNot(contains('2 days'))));
    // without its day, and for a reason of a later server, a sentence stands and no empty line
    expect((lines[2].text, lines[3].text), (AppLocalizationsEn().periodCheckUnknown, AppLocalizationsEn().periodCheckUnknown));
  });

  test('the check and the export ask for what the books leave out', () async {
    final s = _server({'till_sales_not_in_books_v1', 'till_sales_left_out_v1'});
    expect((await s.reader.read(_december)).single.sales, 3);
    expect(s.asked, ['till_sales_not_in_books_v1']);
  });

  test('an older server answers with the count it has', () async {
    final s = _server({'till_sales_left_out_v1'});
    expect((await s.reader.read(_december)).single.sales, 3);
    expect(s.asked, ['till_sales_not_in_books_v1', 'till_sales_left_out_v1']);
  });

  test('a return asks for what returns leave out, a file from the documents for every sale, also of an older server', () async {
    final now = _server({'till_sales_not_in_returns_v1', 'till_sales_not_in_documents_v1'});
    await now.returns.read(_december);
    await now.returns.ofDocuments.read(_december);
    expect(now.asked, ['till_sales_not_in_returns_v1', 'till_sales_not_in_documents_v1']);
    final older = _server({'till_sales_left_out_v1'});
    expect((await older.returns.ofDocuments.read(_december)).single.sales, 3);
    expect(older.asked, ['till_sales_not_in_documents_v1', 'till_sales_left_out_v1']);
  });

  test('an older server has nothing of the till in its returns, and says so without an error', () async {
    final older = _server({'till_sales_left_out_v1'});
    expect(await older.returns.inReturns.read((workspaceId: 'w', from: DateTime(2026, 12), to: DateTime(2026, 12, 31))), isNull);
    expect(await older.returns.inReturns.months('w'), isEmpty);
    expect(older.asked, ['till_in_returns_v1', 'till_report_months_v1']);
    final refused = _server({}, refusal: 403, code: DkCode.dkn01);
    await expectLater(refused.returns.inReturns.months('w'), throwsA(isA<PostgrestException>()));
    await expectLater(older.returns.inReturns.takeIn('d1'), throwsA(isA<PostgrestException>()), reason: 'an act is never answered as done');
  });

  test('a refusal stays a refusal and is not asked the old way', () async {
    final s = _server(const {}, refusal: 403, code: PgCode.insufficientPrivilege);
    await expectLater(s.reader.read(_december), throwsA(isA<PostgrestException>()));
    expect(s.asked, ['till_sales_not_in_books_v1']);
  });

  testWidgets('a page of the books shows the count of the books, a return the whole one', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tillSalesLeftOutReaderProvider.overrideWithValue(_Counts(9)),
          tillSalesNotInBooksReaderProvider.overrideWithValue(_Counts(2)),
          enabledFeatureKeysProvider.overrideWithValue(const {}),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Column(
              children: [
                TillSalesLeftOutSection(period: _december, books: true),
                TillSalesLeftOutSection(period: _december),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('2 sales'), findsOneWidget);
    expect(find.textContaining('9 sales'), findsOneWidget);
  });
}
