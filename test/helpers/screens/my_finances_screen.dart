// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Shared pump/fixtures that used to live in my_finances_screen_test.dart and were borrowed by
// importing that test file (#2601). Moved verbatim.

import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart' show sessionSourceFromAuth;
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/presentation/screens/my_finances_screen.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../mock_providers.dart';

FinanceInvoice invoice(
  String id, {
  String ws = 'Office A',
  FinanceState state = FinanceState.open,
  DateTime? due,
  int total = 10000,
  int paid = 0,
  String currency = 'EUR',
  int reminders = 0,
}) => FinanceInvoice(
  timezone: 'Europe/Paris',
  id: id,
  workspaceId: 'ws-$ws',
  workspaceName: ws,
  number: 'INV-$id',
  issuedAt: DateTime.utc(2026, 9),
  dueOn: due,
  totalCents: total,
  paidCents: paid,
  currency: currency,
  state: state,
  reminderCount: reminders,
);

/// Below 840, where others can see the screen, the sums wait ("EUR ••••"): the eye beside them shows them.
Future<void> showSums(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('finances-summary-eye')));
  await tester.pumpAndSettle();
}

/// The menu behind the three dots of the document [id]: its export, my groups and what else is asked for less often.
Future<void> openMenuOf(WidgetTester tester, String id) async {
  final dots = find.byKey(ValueKey('finances-more-$id'));
  await tester.ensureVisible(dots);
  await tester.pumpAndSettle();
  await tester.tap(dots);
  await tester.pumpAndSettle();
}

/// A few frames, for a page that does not come to rest: while a business is still being read, the thin line under the
/// tools keeps moving.
Future<void> someFrames(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// [settles] is false where a business of [overview] is still being read.
Future<void> show(
  WidgetTester tester,
  FinanceOverview overview, {
  String? workspaceId,
  FakeWorkspaceRepository? workspace,
  FakeAuthRepository? auth,
  Map<String, BusinessMoment> dated = const {},
  bool settles = true,
}) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = FakeAccountActivityRepository()..financeOverview = overview;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          auth: auth ?? FakeAuthRepository.signedIn(),
          accountActivity: repo,
          workspace: workspace,
        ),
        if (dated.isNotEmpty) datedBusinessesProvider.overrideWithValue(dated),
        // who is signed in, as the app hands it to core, for a test that changes it
        if (auth != null) sessionSourceFromAuth,
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MyFinancesScreen(workspaceId: workspaceId),
      ),
    ),
  );
  settles ? await tester.pumpAndSettle() : await someFrames(tester);
}
