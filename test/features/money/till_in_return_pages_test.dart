// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of a VAT return says what it holds of the till and which day nobody closed; for a return declared without the till
// the owner, and only the owner, takes its sales into the next one.
import 'package:deskilo/features/money/domain/vat_return_documents.dart';
import 'package:deskilo/features/money/presentation/screens/vat_return_page.dart';
import 'package:deskilo/features/money/presentation/widgets/till_in_return_section.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart';
import 'package:deskilo/features/money/providers/vat_declaration_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'purchase_tax_kit.dart';
import 'till_in_returns_fake.dart';

/// The return of November, declared or not, before the till stood in returns or after.
VatDeclaration _november({bool filed = false, bool without = false, int tillMinor = 0}) => VatDeclaration(
  id: 'd1',
  workspaceId: 'ws-1',
  periodStart: DateTime(2026, 11),
  periodEnd: DateTime(2026, 11, 30),
  status: filed ? 'filed' : 'prepared',
  lines: [
    VatDeclarationLine(percent: 20, category: 'S', netCents: 15000, vatCents: 3000, grossCents: 18000, invoiceCount: 1, tillGrossCents: tillMinor),
  ],
  totalNetCents: 15000,
  totalVatCents: 3000,
  currency: 'EUR',
  invoiceCount: 1,
  createdAt: DateTime.utc(2026, 12, 2),
  tillLeftOut: without,
);

/// The reader as a member of the business.
Member _me({bool owner = false, CoOwnerStatus coOwner = CoOwnerStatus.none}) =>
    Member(id: 'm1', workspaceId: 'ws-1', userId: 'u1', isOwner: owner, isAdmin: true, coOwner: coOwner, status: MemberStatus.active);

void main() {
  late FakeTill till;
  setUp(() => till = FakeTill());

  /// Shows the page of [declaration] to [me].
  Future<void> show(
    WidgetTester tester,
    VatDeclaration declaration, {
    Member? me,
    double width = 1440,
    List<VatBoxDocuments> boxes = const [],
  }) {
    final purchases = purchasesWithoutDocument();
    return pumpPurchaseTax(
      tester,
      const VatReturnPage(declarationId: 'd1'),
      page: true,
      width: width,
      overrides: [
        ...purchaseTaxOverrides(purchases, TaxesUnderTest(purchases.taxes)),
        invoicingBusinessProvider.overrideWithValue((id: 'ws-1', currency: 'EUR', country: 'FR', dayOf: (d) => DateTime(d.year, d.month, d.day))),
        myPermissionsProvider.overrideWithValue(const {}),
        myMemberProvider.overrideWith((ref) async => me ?? _me(owner: true)),
        vatReturnBoxesProvider.overrideWith((ref, id) async => (declaration: declaration, boxes: boxes)),
        tillSalesLeftOutReaderProvider.overrideWithValue(till),
      ],
    );
  }

  for (final width in [390.0, 1440.0]) {
    testWidgets('the return says what the till sold of it and which day is not closed, at ${width.toInt()}', (tester) async {
      till.inside
        ..taken = true
        ..held = TillInReturns(
          currency: 'EUR',
          sales: 3,
          salesMinor: 12855,
          notClosed: [
            (day: DateTime(2026, 11, 28), till: 'Front counter', totalMinor: 1055),
            (day: DateTime(2026, 11, 29), till: '', totalMinor: 2000),
          ],
        );
      await show(tester, _november(tillMinor: 9255), width: width);
      expect(find.textContaining('92.55 of this return was sold at the till'), findsOneWidget);
      expect(find.textContaining('Front counter: not closed'), findsOneWidget);
      expect(find.textContaining('2026, Till: not closed'), findsOneWidget, reason: 'the only till of a business may have no name');
      expect(find.textContaining('10.55, is in here and not yet in the books'), findsOneWidget);
      expect(find.byKey(const ValueKey('till-take-in')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a box with sales at the till says when its invoices changed since the return', (tester) async {
    VatBoxDocuments box(String code, int today) => VatBoxDocuments(
      box: VatFormBox(code: code, label: 'Sales $code', netCents: 15000, vatCents: 3000),
      documents: const [],
      today: null,
      holdsTill: true,
      besideTill: (declared: 8745, today: today),
    );
    await show(tester, _november(filed: true, tillMinor: 9255), boxes: [box('A1', 8745), box('A2', 9945)]);
    String said() => tester.widget<Text>(find.byKey(const ValueKey('vat-return-comparison'))).data!;
    await tester.tap(find.byKey(const ValueKey('vat-return-box-A1')));
    await tester.pumpAndSettle();
    expect(said(), startsWith('This box also holds sales at the till'));
    expect(said(), isNot(contains('since the return')));
    await tester.tap(find.byKey(const ValueKey('vat-return-box-A2')));
    await tester.pumpAndSettle();
    expect(said(), allOf(contains('87.45'), contains('99.45'), contains('12.00 more since the return')));
  });

  testWidgets('a business without a till, and an older server, say nothing', (tester) async {
    till.inside
      ..taken = true
      ..held = null;
    await show(tester, _november());
    expect(find.byKey(const ValueKey('till-in-return')), findsNothing);
  });

  testWidgets('a failed read says so and is read again', (tester) async {
    till.inside.unreadable = true;
    await show(tester, _november());
    expect(find.text('What the till adds in here could not be read.'), findsOneWidget);
    till.inside.unreadable = false;
    await tester.tap(find.byKey(const ValueKey('till-in-return-retry')));
    await tester.pumpAndSettle();
    expect(find.text('What the till adds in here could not be read.'), findsNothing);
  });

  testWidgets('the owner takes the sales in after the question; a refusal leaves them listed', (tester) async {
    await show(tester, _november(filed: true, without: true));
    Future<void> tap(String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }

    await tap('till-take-in');
    await tap('till-take-in-cancel');
    expect(till.inside.taken, isFalse);
    till.inside.refuses = true;
    await tap('till-take-in');
    await tap('till-take-in-confirm');
    expect(find.textContaining('2 sales at the till'), findsOneWidget);
    till.inside.refuses = false;
    await tap('till-take-in');
    await tap('till-take-in-confirm');
    expect(till.inside.taken, isTrue);
    expect(find.textContaining('2 sales at the till'), findsNothing);
    expect(find.byKey(const ValueKey('till-take-in')), findsNothing);
  });

  testWidgets('a co-owner may, another member and an open return may not', (tester) async {
    await show(tester, _november(filed: true, without: true), me: _me(coOwner: CoOwnerStatus.active));
    expect(find.descendant(of: find.byType(TillTakeInButton), matching: find.byKey(const ValueKey('till-take-in'))), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await show(tester, _november(filed: true, without: true), me: _me());
    expect(find.textContaining('2 sales at the till'), findsOneWidget);
    expect(find.byKey(const ValueKey('till-take-in')), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await show(tester, _november(filed: true));
    expect(find.byKey(const ValueKey('till-take-in')), findsNothing);
  });

  testWidgets('a question that is only closed is no agreement', (tester) async {
    late BuildContext page;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            page = context;
            return const SizedBox.expand();
          },
        ),
      ),
    );
    final answer = confirmTillTakeIn(page);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(await answer, isFalse);
  });
}
