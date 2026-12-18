// SPDX-License-Identifier: AGPL-3.0-or-later
// #1791: history shows every owned workspace and original currency; retry,
// pagination and logout must not lose records or expose another account's view.
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/demo/data/personal_preferences_repository.dart';
import 'package:deskilo/core/ui/async_read_body.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/money/domain/account_activity.dart';
import 'package:deskilo/features/money/domain/finance_hosts.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/presentation/screens/account_activity_screen.dart';
import 'package:deskilo/features/money/providers/finance_host_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

AccountActivity entry(int number, {String currency = 'EUR'}) => AccountActivity(
  id: '$number',
  workspaceId: 'workspace-$number',
  workspaceName: 'Office $number',
  occurredAt: DateTime.utc(2026, 9, 28).subtract(Duration(minutes: number)),
  reference: 'INV-$number',
  description: 'Desk use',
  currency: currency,
  status: 'issued',
  amountCents: 1200,
);

/// Connected hosts answering their history pages; one not in [rows] is
/// down.
class _Hosts implements FinanceHostReader {
  _Hosts(this.rows);

  final Map<String, List<AccountActivity>> rows;

  @override
  Future<FinanceOverview> overview(FinanceHost host) async =>
      const FinanceOverview();

  @override
  Future<List<AccountActivity>> activity(
    FinanceHost host,
    AccountActivityKind kind, {
    ActivityCursor? before,
  }) async =>
      rows[host.installationId] ?? (throw StateError('offline'));
}

Future<void> showHistory(
  WidgetTester tester,
  FakeAccountActivityRepository repo,
  FakeAuthRepository auth,
) async {
  await pumpApp(
    tester,
    const AccountActivityScreen(),
    overrides: standardTestOverrides(auth: auth, accountActivity: repo),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'foreign invoices remain visible when home and another server are offline',
    (tester) async {
      final auth = FakeAuthRepository.signedIn();
      await pumpApp(
        tester,
        const AccountActivityScreen(),
        overrides: [
            ...standardTestOverrides(
              auth: auth,
              accountActivity: FakeAccountActivityRepository()
                ..unavailable = true,
            ),
            financeHostsProvider.overrideWith(
              (ref) async => const [
                FinanceHost(
                  installationId: 'one',
                  workspaceIds: ['w1'],
                  labels: ['one.example'],
                ),
                FinanceHost(
                  installationId: 'two',
                  workspaceIds: ['w2'],
                  labels: ['two.example'],
                ),
              ],
            ),
            financeHostReaderProvider.overrideWithValue(
              _Hosts({'one': [entry(99, currency: 'USD')]}),
            ),
            financeReadLimitsProvider.overrideWith(
              (ref) async => const FinanceReadLimits(
                concurrency: 2,
                timeout: Duration(seconds: 5),
              ),
            ),
        ],
      );
      await tester.pumpAndSettle();
      expect(find.text('Office 99'), findsOneWidget);
      expect(find.text('one.example'), findsOneWidget);
      expect(find.text('two.example'), findsOneWidget);
      // #4414: an unavailable server is the shared read failure, with Try again.
      expect(find.byType(ReadFailureBanner), findsWidgets);
      await auth.signOut();
      await tester.pumpAndSettle();
      expect(find.text('Office 99'), findsNothing);
    },
  );

  testWidgets('payment preference is saved from the personal history screen', (
    tester,
  ) async {
    final preferences = FakePersonalPreferencesRepository();
    await pumpApp(
      tester,
      const AccountActivityScreen(),
      overrides: standardTestOverrides(
        auth: FakeAuthRepository.signedIn(),
        personalPreferences: preferences,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<AccountActivityKind>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Payments').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AppDropdownField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Stripe').last);
    await tester.pumpAndSettle();
    expect(preferences.defaults['payment_provider'], 'stripe');
  });

  testWidgets('own workspaces retain currency and logout hides all history', (
    tester,
  ) async {
    final auth = FakeAuthRepository.signedIn();
    final repo = FakeAccountActivityRepository()
      ..records[AccountActivityKind.invoices] = [
        entry(1),
        entry(2, currency: 'USD'),
      ];
    await showHistory(tester, repo, auth);
    expect(find.text('Office 1'), findsOneWidget);
    expect(find.text('Office 2'), findsOneWidget);
    expect(find.textContaining('€'), findsOneWidget);
    // #3599 — a dollar sign names seven currencies: the history says USD.
    expect(find.textContaining('USD'), findsOneWidget);
    expect(find.textContaining(r'$'), findsNothing);
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(find.text('Office 1'), findsNothing);
  });

  testWidgets('failure shows retry instead of an empty financial history', (
    tester,
  ) async {
    final repo = FakeAccountActivityRepository()..unavailable = true;
    await showHistory(tester, repo, FakeAuthRepository.signedIn());
    expect(find.text('No records to display.'), findsNothing);
    repo.unavailable = false;
    repo.records[AccountActivityKind.invoices] = [entry(7)];
    await tester.tap(find.byKey(const ValueKey('account-activity-failed')));
    await tester.pumpAndSettle();
    expect(find.text('Office 7'), findsOneWidget);
  });

  test(
    'cursor includes every row with stable ordering and no duplicate boundary',
    () async {
      final repo = FakeAccountActivityRepository()
        ..records[AccountActivityKind.invoices] = [
          for (var i = 0; i < 51; i++) entry(i),
        ];
      final first = await repo.list(AccountActivityKind.invoices);
      final second = await repo.list(
        AccountActivityKind.invoices,
        before: first.last.cursor,
      );
      expect(first, hasLength(50));
      expect(second.single.id, '50');
    },
  );
}
