// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An amount the person asked for is shown to them, there and then: it is hidden again once the app was out of sight or
// another account signed in, on Today and in My finances. Whoever chose to always see amounts still does, and an amount
// hidden by hand stays hidden.
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/privacy/private_values.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/my_finances_screen.dart' show invoice, show, showSums;
import 'me_app.dart';

const _always = PrivateValuesPolicy(enabled: true, account: PrivateValuesChoice.shown);

Finder _key(String key) => find.byKey(ValueKey(key));

/// What stands under [key], hidden.
Finder _hidden(String key) => find.descendant(of: _key(key), matching: find.textContaining('••••'));

FinanceOverview _owed() => FinanceOverview(invoices: [invoice('eur', ws: 'One', due: DateTime(2999))]);

/// The app goes out of sight and comes back, step by step as every platform reports it.
Future<void> _away(WidgetTester tester) async {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pumpAndSettle();
}

/// Today with one invoice to pay.
Future<void> _pumpToday(WidgetTester tester, {FakeAuthRepository? auth, PrivateValuesPolicy? policy}) async {
  final router = await pumpMeApp(
    tester,
    workspace: twoSpaces(),
    auth: auth,
    accountActivity: FakeAccountActivityRepository()..financeOverview = _owed(),
    size: const Size(420, 2600),
    extraOverrides: [
      personalShellEnabledProvider.overrideWithValue(true),
      if (policy != null) privateValuesPolicyProvider.overrideWithValue(policy),
    ],
  );
  await goTo(tester, router, '/me');
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

const _row = 'me-overview-document|ws-One|eur', _amount = 'me-overview-amount-document|ws-One|eur';

void main() {
  group('Today', () {
    testWidgets('the sums and the amount of a document are hidden again after the background', (tester) async {
      await _pumpToday(tester);
      await _tap(tester, 'me-money-eye');
      await _tap(tester, _amount);
      expect(_hidden('me-money-pay-EUR'), findsNothing);
      expect(_hidden(_row), findsNothing);
      await _away(tester);
      expect(_hidden('me-money-pay-EUR'), findsOneWidget);
      expect(_hidden(_row), findsOneWidget);
      // and shown again when asked for again
      await _tap(tester, 'me-money-eye');
      expect(_hidden('me-money-pay-EUR'), findsNothing);
    });

    testWidgets('something over the app for a moment hides nothing', (tester) async {
      await _pumpToday(tester);
      await _tap(tester, 'me-money-eye');
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(_hidden('me-money-pay-EUR'), findsNothing);
    });

    testWidgets('always show stays as it is; what was hidden by hand stays hidden', (tester) async {
      await _pumpToday(tester, policy: _always);
      expect(_hidden('me-money-pay-EUR'), findsNothing);
      await _away(tester);
      expect(_hidden('me-money-pay-EUR'), findsNothing);
      await _tap(tester, 'me-money-eye');
      expect(_hidden('me-money-pay-EUR'), findsOneWidget);
      await _away(tester);
      expect(_hidden('me-money-pay-EUR'), findsOneWidget);
    });
  });

  group('My finances', () {
    testWidgets('the sums and the amount of a document are hidden again after the background', (tester) async {
      await show(tester, _owed());
      await showSums(tester);
      await _tap(tester, 'finances-amount-eur');
      expect(find.textContaining('••••'), findsNothing);
      await _away(tester);
      expect(find.textContaining('EUR ••••'), findsNWidgets(2));
    });

    testWidgets('another account that signs in finds them hidden', (tester) async {
      final auth = FakeAuthRepository.signedIn();
      await show(tester, _owed(), auth: auth);
      await showSums(tester);
      await _tap(tester, 'finances-amount-eur');
      auth.signInAs('user-2');
      await tester.pumpAndSettle();
      expect(find.textContaining('EUR ••••'), findsNWidgets(2));
    });
  });
}
