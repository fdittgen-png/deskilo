// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Invoice schedule" says when the run last took place, what it issued and could not issue, and the next day by the calendar
// of the business; it opens the list whenever that holds anything.
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/presentation/invoicing/not_issued_list.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_rules_dialog.dart';
import 'package:deskilo/features/money/providers/billing_run_overview_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _en = AppLocalizationsEn();
final _link = find.byKey(const ValueKey('billing-last-run-missed'));

/// A planned expense that was not entered.
const _expense = NotIssued(
  memberId: null,
  name: 'Rent',
  kind: NotIssuedKind.expenseSchedule,
  subjectId: 's1',
  period: '2026-12',
  reason: NotIssuedReason.refused,
);

/// The last run of 29 December, noon UTC, which was the 30th in the business.
BillingRun _run({int issued = 2, int notIssued = 0, DateTime? day}) =>
    (ranAt: DateTime.utc(2026, 12, 29, 12), day: day, issued: issued, notIssued: notIssued);

/// Opens the dialog in a business thirteen hours ahead of UTC, on the instant of its last run.
Future<void> _open(
  WidgetTester tester,
  BillingRunOverview Function() overview, {
  BillingRules rules = BillingRules.defaults,
}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      clockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 12, 29, 12))), realClockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 12, 29, 12))),
      businessDateOfProvider.overrideWithValue((t) {
        final there = t.toUtc().add(const Duration(hours: 13));
        return DateTime(there.year, there.month, there.day);
      }),
      billingRulesProvider.overrideWith((ref) async => rules),
      billingRunOverviewProvider.overrideWith((ref) async => overview()),
      enabledFeaturesSyncProvider.overrideWithValue(const {
        WorkspaceFeature.invoicing,
        WorkspaceFeature.subscriptionInvoices,
        WorkspaceFeature.usageInvoices,
      }),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Consumer(
        builder: (context, ref, _) =>
            TextButton(onPressed: () => showBillingRulesDialog(context, ref), child: const Text('open')),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// The text keyed [key].
String _text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  testWidgets('before the first run it says so', (tester) async {
    await _open(tester, () => BillingRunOverview.none);
    expect(_text(tester, 'billing-last-run'), _en.billingNoRunYet);
    expect(_link, findsNothing);
  });

  testWidgets("a run with nothing missed says its day and the next one by the business's calendar", (tester) async {
    await _open(tester, () => BillingRunOverview(lastRun: _run()));
    expect(_text(tester, 'billing-last-run'), allOf(contains('30'), contains('2 invoices issued')));
    // 29 December is over there, so the next day is the one for February
    expect(_text(tester, 'billing-when-line'), 'Issued on Jan 29 for February');
    expect(_link, findsNothing);
  });

  testWidgets('the day of the last run is the one the business had, not the real one of the server', (tester) async {
    // a test business on a chosen date: the run of its 1 February took place on the real 29 December
    final overview = BillingRunOverview.fromJson(const {
      'last_run': {'looked_through': '2027-02-01', 'ran_at': '2026-12-29T12:00:00Z', 'issued': 2, 'not_issued': 0},
    });
    await _open(tester, () => overview);
    expect(_text(tester, 'billing-last-run'), _en.billingLastRun('Feb 1', 2));
  });

  testWidgets('a run whose day is not known shows the day of its real moment', (tester) async {
    final overview = BillingRunOverview.fromJson(const {
      'last_run': {'ran_at': '2026-12-29T12:00:00Z', 'issued': 2, 'not_issued': 0},
    });
    await _open(tester, () => overview);
    expect(_text(tester, 'billing-last-run'), _en.billingLastRun('Dec 30', 2));
  });

  testWidgets('0 days reads as the first of the month', (tester) async {
    await _open(
      tester,
      () => BillingRunOverview(lastRun: _run()),
      rules: const BillingRules(subscriptionAdvanceDays: 0),
    );
    expect(_text(tester, 'billing-when-line'), allOf(startsWith(_en.billingFirstOfMonth), contains('January')));
  });

  testWidgets('what the run missed is counted and opens the list', (tester) async {
    await _open(tester, () => BillingRunOverview(lastRun: _run(notIssued: 1), expenses: const [_expense]));
    expect(find.descendant(of: _link, matching: find.text(_en.billingLastRunMissed(1))), findsOneWidget);
    await tester.tap(_link);
    await tester.pumpAndSettle();
    expect(find.byType(NotIssuedList).hitTestable(), findsOneWidget);
    expect(find.text('Rent'), findsOneWidget);
  });

  testWidgets('the list is opened also when the last run missed nothing, or none has taken place', (tester) async {
    for (final last in [_run(), null]) {
      await _open(tester, () => BillingRunOverview(lastRun: last, expenses: const [_expense]));
      expect(find.descendant(of: _link, matching: find.text(_en.notIssuedShow)), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('what was missed and is made since stays a figure of that run, with no list to open', (tester) async {
    await _open(tester, () => BillingRunOverview(lastRun: _run(notIssued: 1)));
    expect(find.text(_en.billingLastRunMissed(1)), findsOneWidget);
    expect(_link, findsNothing);
  });

  testWidgets('unread, it is said and read again on request', (tester) async {
    var fails = true;
    await _open(tester, () => fails ? throw StateError('down') : BillingRunOverview(lastRun: _run()));
    expect(find.byKey(const ValueKey('billing-last-run')), findsNothing);
    final again = find.text(_en.commonRetry);
    expect(again, findsOneWidget);
    fails = false;
    await tester.ensureVisible(again);
    await tester.tap(again);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('billing-last-run')), findsOneWidget);
  });
}
