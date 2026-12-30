// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #925 — the one screen for every number series: reached from Settings
// by the owner, live preview while typing, save through the repository.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/settings_sections.dart';

Future<DemoMoney> pumpSettings(
  WidgetTester tester, {
  Map<String, dynamic> featureFlags = const {},
  Clock? clock,
}) async {
  final money = DemoMoney();
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: featureFlags,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(money: money, workspace: workspace, clock: clock),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.settings_outlined));
  await tester.pumpAndSettle();
  await showWorkspaceSettings(tester);
  return money;
}

const _on = {'invoicing': true, 'numberSequences': true};
final _tile = find.byKey(const ValueKey('settings-number-sequences'));

/// Settings, then the number sequences screen, with [flags] on.
Future<void> openSeries(WidgetTester tester, Map<String, dynamic> flags, {Clock? clock}) async {
  await pumpSettings(tester, featureFlags: flags, clock: clock);
  await tester.scrollUntilVisible(_tile, 300, scrollable: find.byType(Scrollable).first);
  await tester.ensureVisible(_tile);
  await tester.pumpAndSettle();
  await tester.tap(_tile);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the tile is absent while the feature is off', (tester) async {
    await pumpSettings(tester, featureFlags: {'invoicing': true});
    expect(_tile, findsNothing);
  });

  testWidgets('the year of the next number is that of the business, wherever the device is', (tester) async {
    // half past midnight on 1 January in the business; still 31 December in Greenwich
    await openSeries(tester, _on, clock: FixedClock(DateTime.utc(2026, 12, 31, 23, 30)));
    expect(find.textContaining('INV-2027-0001'), findsOneWidget);
  });

  testWidgets('every series on one screen, previewed on the workspace clock',
      (tester) async {
    await openSeries(tester, _on);

    // The fake's invoice series is untouched: INV-, year, 4 digits, next 1.
    expect(find.byKey(const ValueKey('number-sequence-invoice')), findsOneWidget);
    expect(find.textContaining('INV-2026-0001'), findsOneWidget);

    // The credit-note series exists beside it even though nothing has
    // ever configured it — that is the point of ONE screen.
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('number-sequence-credit_note')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    final credit = tester.widget<Text>(
      find.byKey(const ValueKey('number-sequence-preview-credit_note')),
    );
    expect(credit.data, contains('2026-0001'));
  });

  testWidgets('#4996 the quotation and sales-order series are absent while '
      'those documents are off', (tester) async {
    await openSeries(tester, _on);
    expect(find.byKey(const ValueKey('number-sequence-quote'), skipOffstage: false), findsNothing);
    expect(find.byKey(const ValueKey('number-sequence-order'), skipOffstage: false), findsNothing);
  });

  testWidgets('#4996 the quotation and sales-order series are listed while '
      'those documents are on, previewed with their own prefix', (tester) async {
    await openSeries(tester, {..._on, 'customerQuotes': true, 'billingCustomers': true,
        'standaloneInvoicing': true, 'salesOrders': true});
    for (final journal in ['quote', 'order']) {
      final preview = find.byKey(ValueKey('number-sequence-preview-$journal'));
      await tester.scrollUntilVisible(preview, 300, scrollable: find.byType(Scrollable).first);
      final prefix = journal == 'quote' ? 'QUO-' : 'ORD-';
      expect(tester.widget<Text>(preview).data, contains('${prefix}2026-0001'));
    }
  });

  testWidgets('typing reformats the preview live; save goes through the '
      'repository and never takes a number', (tester) async {
    final money = await pumpSettings(tester, featureFlags: _on);
    await tester.scrollUntilVisible(
      _tile,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(_tile);
    await tester.pumpAndSettle();
    await tester.tap(_tile);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('number-sequence-prefix-invoice')),
      'F-',
    );
    await tester.pump();
    expect(find.textContaining('F-2026-0001'), findsOneWidget);
    expect(find.textContaining('INV-2026-0001'), findsNothing);

    final save = find.byKey(const ValueKey('number-sequence-save-invoice'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(money.lastNumberSequence?.journal, 'invoice');
    expect(money.lastNumberSequence?.prefix, 'F-');
    expect(money.lastNumberSequence?.nextValue, 1,
        reason: 'saving a format takes no number');
  });

  testWidgets('#1320 — the restart offers only what the date can carry, and '
      'follows the date down', (tester) async {
    final money = await pumpSettings(tester, featureFlags: _on);
    await _openSequences(tester);

    expect(_offeredResets(tester, NumberDatePart.year),
        [NumberReset.never, NumberReset.yearly],
        reason: 'the untouched invoice series prints the year');

    await _pickDate(tester, 'Year-month');
    expect(_offeredResets(tester, NumberDatePart.yearMonth), NumberReset.values);

    await _pickDate(tester, 'None');
    expect(_offeredResets(tester, NumberDatePart.none), [NumberReset.never]);

    final save = find.byKey(const ValueKey('number-sequence-save-invoice'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(money.lastNumberSequence?.datePart, NumberDatePart.none);
    expect(money.lastNumberSequence?.reset, NumberReset.never,
        reason: 'the yearly restart followed the date down — an invalid pair '
            'is never saved');
  });

  testWidgets('#1320 — removing the date from a series that issued numbers is '
      'blocked until the prefix changes', (tester) async {
    final money = await pumpSettings(tester, featureFlags: _on);
    money.numberSequences['invoice'] =
        const NumberSequence(journal: 'invoice', prefix: 'INV-', nextValue: 57);
    await _openSequences(tester);

    await _pickDate(tester, 'None');
    final save = find.byKey(const ValueKey('number-sequence-save-invoice'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNull,
        reason: 'INV-2026-0057 and INV-2027-0057 would both read INV-0057');

    await tester.enterText(
        find.byKey(const ValueKey('number-sequence-prefix-invoice')), 'F-');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull,
        reason: 'a new prefix keeps the new numbers apart');
  });

  testWidgets('#4877 -- leaving with an unsaved series asks; once saved, it leaves at once', (tester) async {
    await pumpSettings(tester, featureFlags: _on);
    // Timed steps, within the file's settle budget: a scroll, a page, a dialog each finish in well under a second.
    Future<void> step() async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    await tester.scrollUntilVisible(_tile, 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(_tile);
    await step();
    await tester.tap(_tile);
    await step();
    await tester.enterText(find.byKey(const ValueKey('number-sequence-prefix-invoice')), 'FA-');
    await tester.pump();

    void leave() => GoRouter.of(tester.element(find.byKey(const ValueKey('number-sequence-invoice')))).go('/settings');
    leave();
    await step();
    expect(find.byKey(const ValueKey('unsaved-changes-dialog')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('unsaved-changes-keep')));
    await step();
    expect(find.textContaining('FA-2026-0001'), findsOneWidget, reason: 'still editing');

    final save = find.byKey(const ValueKey('number-sequence-save-invoice'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await step();
    leave();
    await step();
    expect(find.byKey(const ValueKey('unsaved-changes-dialog')), findsNothing);
    expect(find.byKey(const ValueKey('number-sequence-invoice')), findsNothing, reason: 'left');
  });
}

Future<void> _openSequences(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    _tile,
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(_tile);
  await tester.pumpAndSettle();
  await tester.tap(_tile);
  await tester.pumpAndSettle();
}

Future<void> _pickDate(WidgetTester tester, String label) async {
  final date = find.byKey(const ValueKey('number-sequence-date-invoice'));
  await tester.ensureVisible(date);
  await tester.pumpAndSettle();
  await tester.tap(date);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();

}

/// The restarts the invoice card's picker offers — read from the picker,
/// because what is on offer IS the rule under test.
List<NumberReset?> _offeredResets(WidgetTester tester, NumberDatePart datePart) =>
    tester
        .widget<AppDropdownField<NumberReset>>(find.byKey(
            ValueKey('number-sequence-reset-invoice-${datePart.name}')))
        .items
        .map((item) => item.$1)
        .toList();
