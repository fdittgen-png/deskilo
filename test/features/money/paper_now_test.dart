// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: a paper is dated with the present day of the open business: on its calendar, and on the date a test business was
// set to. Opening another business without a restart leaves neither behind.
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/report_data_letters.dart';
import 'package:deskilo/features/money/domain/report_facts.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/report_facts_of.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/invoice_day_files.dart';

/// Real time: half past eleven in the evening of 11 November 2026, UTC.
final _real = DateTime.utc(2026, 11, 11, 23, 30);

Workspace _business(String id, String zone) => Workspace(
  id: id, name: id, countryCode: 'FR', currencyCode: 'EUR', timezone: zone, inviteCode: '', defaultLocale: 'en',
);

class _Open extends Notifier<Workspace> {
  @override
  Workspace build() => _business('paris', 'Europe/Paris');

  void open(Workspace other) => state = other;
}

final _open = NotifierProvider<_Open, Workspace>(_Open.new);

void main() {
  testWidgets('a reminder has the day of the open business, and the one a test business was set to', (tester) async {
    late WidgetRef ref;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        realClockProvider.overrideWithValue(FixedClock(_real)),
        currentWorkspaceProvider.overrideWith((ref) async => ref.watch(_open)),
        // the business in Paris stands on 31 January 2027, a quarter to one at night there
        businessMomentProvider.overrideWith((ref) => ref.watch(currentWorkspaceProvider).value?.id == 'paris'
            ? BusinessMoment(stood: DateTime.utc(2027, 1, 30, 23, 45), heard: _real, zone: 'Europe/Paris')
            : null),
      ],
      child: Consumer(builder: (_, r, _) {
        ref = r;
        r
          ..watch(currentWorkspaceProvider)
          ..watch(clockProvider);
        return const SizedBox();
      }),
    ));
    await tester.pumpAndSettle();

    Map<String, Object?> reminder() => reminderReportData(
      const ReportStrings(),
      ReminderFacts(now: paperNowOf(ref)),
      invoiceOfDayCase(invoiceDayCases.first),
      level: 1,
      reference: ActiveTaxReference.current,
    );
    // issued on 1 January
    expect((reminder()['reminder_date'], reminder()['days_open']), ('Jan 31, 2027', 30));

    ref.read(_open.notifier).open(_business('tokyo', 'Asia/Tokyo'));
    await tester.pumpAndSettle();
    expect(reminder()['reminder_date'], 'Nov 12, 2026', reason: 'real time, on the calendar of Tokyo');

    ref.read(_open.notifier).open(_business('new-york', 'America/New_York'));
    await tester.pumpAndSettle();
    expect(reminder()['reminder_date'], 'Nov 11, 2026', reason: 'real time, on the calendar of New York');
  });

  testWidgets('the day a paper asks the money by is so many calendar days after the day of issue', (tester) async {
    late WidgetRef ref;
    await tester.pumpWidget(ProviderScope(
      overrides: [dunningRulesProvider.overrideWith((ref) async => const DunningRules())],
      child: Consumer(builder: (_, r, _) {
        ref = r;
        r.watch(dunningRulesProvider);
        return const SizedBox();
      }),
    ));
    await tester.pumpAndSettle();
    // half past midnight in Paris on 20 October 2026, before the night of 25 hours: 14 times 24 hours later is still the 2nd
    final invoice = invoiceOfDayCase((
      business: 'paris', zone: 'Europe/Paris', issuedAt: '2026-10-19T22:30:00+00:00', day: '2026-10-20', printed: '',
    ));
    expect(invoiceDueAt(ref, invoice), DateTime(2026, 11, 3));
  });
}
