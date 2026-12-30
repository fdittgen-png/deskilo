// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a date of the person's own calendar leads in the app: the due day of an invoice to that invoice in their finances, in
// both forms of Me, and work they were given to their page Time.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../helpers/board_finders.dart';
import '../helpers/mock_providers.dart';
import '../helpers/which_me.dart';

final _now = DateTime(2026, 5, 13, 8);

/// The calendar of a person with one due day and one event they were given.
class _Calendar implements MeCalendarRepository {
  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async =>
      MeCalendarPage([
        MeCalendarItem(
          kind: MeCalendarKind.invoiceDue, id: 'rose', businessId: 'ws-1', business: 'Atelier', member: true,
          at: DateTime(2026, 5, 13), title: 'Rent', state: 'due', amountMinor: 4000, currency: 'EUR', number: 'A-7',
          invoiceId: 'rose', billedAs: 'Rose Martin', key: 'invoice_due:rose',
        ),
        MeCalendarItem(
          kind: MeCalendarKind.project, id: 'p-1', businessId: 'ws-1', business: 'Atelier', member: true,
          at: DateTime(2026, 5, 13, 9), until: DateTime(2026, 5, 13, 11), title: 'Site visit', state: 'entry', own: true,
          key: 'project:e-1',
        ),
      ]);
}

void main() {
  /// Opens the date called [title] from the calendar of the whole app, under the form of Me that [me] serves.
  Future<ProviderContainer> open(WidgetTester tester, Override me, String title) async {
    tester.view
      ..physicalSize = const Size(1200, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final money = FakeAccountActivityRepository()
      ..financeOverview = FinanceOverview(
        billed: [
          FinanceInvoice(
            timezone: 'Europe/Paris', id: 'rose', workspaceId: 'ws-1', workspaceName: 'Atelier', number: 'A-7',
            issuedAt: DateTime.utc(2026, 4), dueOn: DateTime.utc(2026, 5, 13), totalCents: 10000, paidCents: 6000,
            stillDueCents: 4000, currency: 'EUR', state: FinanceState.partiallyPaid, billedAs: 'Rose Martin',
          ),
        ],
      );
    final workspace = FakeWorkspaceRepository.withWorkspace(
      featureFlags: {for (final f in WorkspaceFeature.values) f.dbKey: true},
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(auth: FakeAuthRepository.signedIn(), accountActivity: money, workspace: workspace, clock: FixedClock(_now)),
          me,
          meCalendarRepositoryProvider.overrideWithValue(_Calendar()),
        ],
        child: const DeskiloApp(),
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    container.read(routerProvider).go('/me/calendar');
    await tester.pumpAndSettle();
    await tester.tap(boardEntry(title).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('me-calendar-peek-open')));
    await tester.pumpAndSettle();
    return container;
  }

  for (final (name, me) in [('tabs', oldMe), ('pages', newMe)]) {
    testWidgets('a due day opens its invoice in my finances, Me with $name', (tester) async {
      await open(tester, me(), 'Rent');
      final peek = find.byKey(const ValueKey('finance-invoice-peek'));
      expect(peek, findsOneWidget);
      expect(find.descendant(of: peek, matching: find.text('Rose Martin')), findsOneWidget);
      expect(find.byKey(const ValueKey('finances-asked-unreadable')), findsNothing);
    });
  }

  testWidgets('work the person was given opens their page Time', (tester) async {
    final container = await open(tester, newMe(), 'Site visit');
    expect(container.read(routerProvider).state.uri.path, '/time');
  });
}
