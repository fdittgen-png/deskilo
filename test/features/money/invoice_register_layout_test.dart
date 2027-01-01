// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4858 — the register read at a desk (1440) and on a phone (390): the number
// is the first column, Period holds only a period, a date reads in the
// interface language as on the invoice sheet, no status is cut, and on a
// phone every card names its number below a filter row that leaves the
// invoices in view. That every invoice is verified stands once above the
// list; one that is not says so on its own row and card.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/features/money/domain/period_label.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_integrity_check.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/figures_whole.dart';
import '../../helpers/mock_providers.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

Finder _k(String key) => find.byKey(ValueKey(key));

/// A monthly invoice, one with no period (a free title that is a raw day),
/// and one whose remainder was cancelled.
Future<DemoMoney> _money() async {
  final money = DemoMoney();
  for (final member in ['member-1', 'member-2', 'member-3']) {
    await money.invoiceCommands.createInvoice(
      workspaceId: 'ws-1',
      memberId: member,
      period: kTestPeriod,
    );
  }
  money.invoices[0] = money.invoices[0].copyWith(
    issuedAt: DateTime(2026, 4, 28, 9),
  );
  money.invoices[1] = money.invoices[1].copyWith(
    period: null,
    title: '2026-05-13',
  );
  final cancelled = money.invoices[2];
  money.invoiceMatchesStore[cancelled.id] = InvoiceMatch(
    invoiceId: cancelled.id,
    paidCents: cancelled.totalCents ~/ 2,
    resolution: MatchResolution.underAccepted.wire,
    matchedAt: kTestNow,
    writeoffAt: kTestNow,
  );
  return money;
}

Future<void> _pump(WidgetTester tester, DemoMoney money, Size size) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(money: money),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
      .read(routerProvider)
      .go('/invoice-register');
  await tester.pumpAndSettle();
}

Finder _in(String scope, Finder f) =>
    find.descendant(of: _k(scope), matching: f);

/// What stands above the register of the integrity of its invoices.
String? _integrity(WidgetTester tester) => tester.widget<Text>(_k('invoice-integrity-all')).data;

void main() {
  // the table measures its values: in the app's font, as at a desk
  setUpAll(loadRealFonts);

  testWidgets('at 1440: the number first, a period or nothing under Period, '
      'the date in words, the whole status', (tester) async {
    final money = await _money();
    await _pump(tester, money, const Size(1440, 900));
    final monthly = money.invoices[0];
    final row = 'records-row-${monthly.id}';

    // The sheet opened from the row says "Issued on <date>": the row reads
    // the same words, never the numeric 28/04/2026.
    await tester.tap(_in(row, find.text(monthly.number)));
    await tester.pumpAndSettle();
    final issued = tester
        .widget<Text>(find.textContaining('Issued on ').first)
        .data!
        .split('Issued on ')
        .last
        .split(' · ')
        .first;
    expect(issued, contains('Apr'));
    final date = _in(row, find.text(issued));
    expect(date, findsOneWidget, reason: 'the date as the sheet says it');
    expect(find.text('28/04/2026'), findsNothing);
    expect(find.text('4/28/2026'), findsNothing);
    final number = tester.getTopLeft(_in(row, find.text(monthly.number)));
    expect(number.dx, lessThan(tester.getTopLeft(date).dx),
        reason: 'the number is the first column');
    expect(_in(row, find.text(monthLabelOf('en', kTestPeriod))), findsOneWidget);

    final free = 'records-row-${money.invoices[1].id}';
    expect(_in(free, find.text(money.invoices[1].number)), findsOneWidget);
    expect(find.text('2026-05-13'), findsNothing,
        reason: 'Period holds a period, never a title or a raw day');

    final status = find.text('Partially paid · remainder cancelled');
    expect(status, findsOneWidget);
    expect(tester.renderObject<RenderParagraph>(status).didExceedMaxLines,
        isFalse, reason: 'no status is cut at 1440');
  });

  testWidgets('at 390: each card names its number, '
      'and the first invoice is in the top third', (tester) async {
    final money = await _money();
    await _pump(tester, money, const Size(390, 844));
    for (final i in money.invoices) {
      final card = 'records-card-${i.id}';
      if (_k(card).evaluate().isEmpty) continue;
      expect(_in(card, find.textContaining(i.number)), findsOneWidget);
    }
    final first = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('records-card-') &&
          !(w.key! as ValueKey<String>).value.startsWith('records-card-tick'),
    ).first;
    expect(tester.getTopLeft(first).dy, lessThan(844 / 3),
        reason: 'the status filters do not fill the first third');
  });

  for (final size in const [Size(1440, 900), Size(390, 844)]) {
    final (row, name) = size.width < 600 ? ('card', 'phone') : ('row', 'desk');
    testWidgets('on a $name that all are verified is said once, above the list', (tester) async {
      final money = await _money();
      await _pump(tester, money, size);
      expect(_integrity(tester), 'Integrity verified: all 3 invoices');
      expect(find.textContaining('Integrity verified'), findsOneWidget);
      expect(find.text('FINGERPRINT'), findsNothing, reason: 'no column says the same of every row');
    });

    testWidgets('on a $name only the exception says so, in a pill a screen reader reads as text', (tester) async {
      final semantics = tester.ensureSemantics();
      final money = await _money();
      final altered = money.invoices[1].id;
      money.integrity[altered] = 'altered';
      await _pump(tester, money, size);
      expect(_integrity(tester), 'Integrity verified: 2 of 3 invoices');
      final mark = _in('records-$row-$altered', _k('invoice-integrity-$altered'));
      expect(find.text('Altered since issue'), findsOneWidget);
      expect(figureProblems(tester, mark), isEmpty);
      for (final i in money.invoices.where((i) => i.id != altered)) {
        expect(_k('invoice-integrity-${i.id}'), findsNothing);
      }
      final node = tester.getSemantics(mark);
      expect(node, isNot(isSemantics(hasCheckedState: true)));
      expect(node, isNot(isSemantics(hasSelectedState: true)));
      semantics.dispose();
    });
  }

  testWidgets('invoices older than the checks: said once when it is true of all', (tester) async {
    final money = await _money();
    for (final i in money.invoices) {
      money.integrity[i.id] = 'unverifiable';
    }
    await _pump(tester, money, const Size(1440, 900));
    expect(_integrity(tester), 'All 3 invoices were issued before integrity checks');
    expect(find.text('Issued before integrity checks'), findsNothing);
  });

  testWidgets('a long register checks its newest invoices, says how many of how many, and the rest on request',
      (tester) async {
    final money = await _money();
    final first = money.invoices.first;
    const more = InvoiceIntegrityCheck.atFirst;
    for (var n = 0; n < more; n++) {
      money.invoices.add(first.copyWith(id: 'more-$n', number: 'F-9$n'));
    }
    await _pump(tester, money, const Size(1440, 900));
    expect(_integrity(tester), 'Integrity verified: $more of ${more + 3} invoices');
    await tester.tap(_k('invoice-integrity-check-rest'));
    await tester.pumpAndSettle();
    expect(_integrity(tester), 'Integrity verified: all ${more + 3} invoices');
    expect(_k('invoice-integrity-check-rest'), findsNothing);
  });
}
