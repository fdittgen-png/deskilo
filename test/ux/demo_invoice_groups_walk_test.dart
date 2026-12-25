// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3556 (part 2) — the Demo walked: Ada files an invoice of a euro business
// and one of the Zurich business, in francs, in a group of her own; the
// group narrows My finances to those two and its header shows one total
// per currency, never one figure across them. The group lives on her
// personal home: no business's invoice changes.
import 'package:deskilo/features/money/domain/finance_filter.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/providers/finance_overview_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/screens/demo_journeys.dart';
import '../helpers/screens/desk_calendar.dart' show goTo;

Future<void> _pumps(WidgetTester tester, [int times = 10]) async {
  for (var i = 0; i < times; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void _closeSheet(WidgetTester tester) => Navigator.of(
  tester.element(find.byKey(const ValueKey('invoice-group-sheet'))),
).pop();

Future<void> _tap(WidgetTester tester, String key) async {
  final button = find.byKey(ValueKey(key));
  await tester.ensureVisible(button);
  await tester.pump();
  await tester.tap(button);
  await _pumps(tester, 5);
}

/// My groups stand behind the three dots of a document.
Future<void> _file(WidgetTester tester, FinanceInvoice invoice) async {
  await _tap(tester, 'finances-more-${invoice.id}');
  await _tap(tester, 'finances-group-${invoice.id}');
}

void main() {
  testWidgets('Ada files a euro invoice and a franc invoice in one group: '
      'two totals, the lists narrowed to them', (tester) async {
    final journey = await pumpDemo(tester, openHub: false);
    await goTo(tester, '/me/data?view=finances');
    await _pumps(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    final overview = container.read(financeOverviewProvider).requireValue;
    final owed = overview.outstanding;
    final eur = owed.firstWhere((i) => i.currency == 'EUR');
    // the Zurich business's invoice in francs, owed or paid
    final chf = newestFirst(overview.invoices.where((i) => i.currency == 'CHF'))
        .first;

    await _file(tester, eur);
    await tester.enterText(
      find.byKey(const ValueKey('invoice-group-new-name')),
      'To reimburse',
    );
    await tester.tap(find.byKey(const ValueKey('invoice-group-create')));
    await _pumps(tester, 5);
    _closeSheet(tester);
    await _pumps(tester, 5);

    // only the Zurich business's documents, as a person narrows the list
    await _tap(tester, 'finances-filter-${chf.networkId}');
    // the francs invoice is paid: in the view of what is paid
    if (!chf.state.owed) await _tap(tester, 'finances-tab-paid');
    await _file(tester, chf);
    await tester.tap(
      find.byKey(const ValueKey('invoice-group-toggle-group-1')),
    );
    await _pumps(tester, 5);
    _closeSheet(tester);
    await _pumps(tester, 5);
    await _tap(tester, 'finances-filter-all');

    final stored = (await journey.fixture.invoiceGroups.groups()).single;
    expect(stored.name, 'To reimburse');
    expect(stored.items.map((i) => i.ref.invoiceId), [eur.id, chf.id]);

    await _tap(tester, 'finances-group-filter-group-1');
    await _tap(tester, 'finances-tab-outstanding');
    final header = find.byKey(const ValueKey('finances-group-header'));
    expect(
      find.descendant(of: header, matching: find.text('2 invoices')),
      findsOneWidget,
    );
    // on a window narrower than a desk the amounts wait until they are asked for
    await _tap(tester, 'finances-group-totals-reveal');
    final totals = tester
        .widget<Text>(find.byKey(const ValueKey('finances-group-totals')))
        .data!;
    expect(totals.split(' · '), hasLength(2), reason: 'one total per currency');
    expect(totals, contains('CHF'));
    expect(find.byKey(ValueKey('finances-invoice-${eur.id}')), findsOneWidget);
    final others = owed.where((i) => i.id != eur.id && i.id != chf.id);
    for (final other in others) {
      expect(
        find.byKey(ValueKey('finances-invoice-${other.id}')),
        findsNothing,
      );
    }
  });
}
