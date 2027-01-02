// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: a page that sends a person to what they owe one business opens My finances on that business's documents,
// with the id of the server in front of the business's own id. Two servers can hold an equal business id, so the whole
// id decides; an address that names the business alone is completed, and never answers "nothing to pay" for it.
import 'package:deskilo/core/backend/operation_context.dart';
import 'package:deskilo/features/money/domain/finance_filter.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/providers/finance_business_key_provider.dart';
import 'package:deskilo/features/money/providers/finance_overview_provider.dart';
import 'package:deskilo/features/money/providers/invoice_group_providers.dart' show financeHomeInstallationProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/my_finances_screen.dart' show invoice, show;

/// One open invoice on each of two servers, of two businesses with the same id of their own.
FinanceOverview _twoServers() => FinanceOverview(
  invoices: [invoice('a').onInstallation('srv-1'), invoice('b').onInstallation('srv-2')],
);

void main() {
  testWidgets('a business named with its server shows its open invoice and no other', (tester) async {
    await show(tester, _twoServers(), workspaceId: 'srv-2:ws-Office A');
    expect(find.textContaining('INV-b'), findsWidgets);
    expect(find.textContaining('INV-a'), findsNothing);
  });

  testWidgets('a business named by its own id alone still shows what is owed to it', (tester) async {
    await show(
      tester,
      FinanceOverview(invoices: [
        invoice('a').onInstallation('srv-1'),
        invoice('c', ws: 'Office B').onInstallation('srv-1'),
      ]),
      workspaceId: 'ws-Office A',
    );
    expect(find.textContaining('INV-a'), findsWidgets);
    expect(find.textContaining('INV-c'), findsNothing);
  });

  testWidgets('an id two servers hold, with nothing that says which, hides no invoice', (tester) async {
    await show(tester, _twoServers(), workspaceId: 'ws-Office A');
    expect(find.textContaining('INV-a'), findsWidgets);
    expect(find.textContaining('INV-b'), findsWidgets);
  });

  test('an id two servers hold is the one of the home server, where that is known', () {
    expect(wholeBusinessId(_twoServers(), 'ws-Office A', home: 'srv-1'), 'srv-1:ws-Office A');
    expect(wholeBusinessId(_twoServers(), 'ws-none', home: 'srv-1'), 'srv-1:ws-none');
    expect(wholeBusinessId(_twoServers(), 'srv-2:ws-Office A', home: 'srv-1'), 'srv-2:ws-Office A');
  });

  test('a page names its business with the server it stands on', () async {
    final container = ProviderContainer(overrides: [
      financeHomeInstallationProvider.overrideWith((ref) async => 'srv-home'),
      financeCurrentTargetProvider.overrideWithValue(
        WorkspaceTarget.local(installationId: 'srv-2', workspaceId: 'ws-1'),
      ),
    ]);
    addTearDown(container.dispose);
    await container.read(financeHomeInstallationProvider.future);
    String key({required bool atHome}) =>
        container.read(financeBusinessKeyProvider((workspaceId: 'ws-1', atHome: atHome)));
    expect(key(atHome: false), 'srv-2:ws-1');
    expect(key(atHome: true), 'srv-home:ws-1');
  });

  test('the names of two businesses with an equal id of their own stay apart', () {
    final overview = FinanceOverview(invoices: [
      invoice('a').onInstallation('srv-1'),
      FinanceInvoice(
        id: 'b', workspaceId: 'ws-Office A', workspaceName: 'Atelier', number: 'INV-b',
        issuedAt: DateTime.utc(2026, 9), totalCents: 100, paidCents: 0, currency: 'EUR', state: FinanceState.open,
      ).onInstallation('srv-2'),
    ]);
    expect(overview.workspaceNames, {'srv-1:ws-Office A': 'Office A', 'srv-2:ws-Office A': 'Atelier'});
  });
}
