// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5148 — the routed money editors ask before they are left with an edit not
// yet saved, and only then: the e-invoice platform, the online-payment
// providers, the repartition wizard and the one-expense split (#5242). "Keep editing" keeps the entry,
// "Discard changes" leaves, an unchanged page leaves without a question, and
// leaving through the router (a menu entry, a link) asks as Back does.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

const _dialog = ValueKey('unsaved-changes-dialog');
const _keep = ValueKey('unsaved-changes-keep');
const _discard = ValueKey('unsaved-changes-discard');

Future<DemoMoney> _open(WidgetTester tester, String route) async {
  final money = DemoMoney();
  await tester.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: const {'onlinePayments': true, 'expenseRepartitionWizard': true, 'expenseRepartition': true},
  );
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(
    legalId: 'HRB 12345 B',
    city: 'Berlin',
    postalCode: '10115',
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(money: money, workspace: workspace),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route));
  await tester.pumpAndSettle();
  return money;
}

/// Back, as the system back button asks the page.
Future<void> _back(WidgetTester tester, Key onPage) async {
  unawaited(Navigator.of(tester.element(find.byKey(onPage))).maybePop());
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, Key field, String text) async {
  await tester.ensureVisible(find.byKey(field));
  await tester.enterText(find.byKey(field), text);
  await tester.pump();
}

/// A tap, and the page settled after it.
Future<void> _tapped(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  group('the e-invoice platform', () {
    const endpoint = ValueKey('einvoice-endpoint');

    testWidgets('unchanged, it leaves without a question', (tester) async {
      await _open(tester, '/einvoice-config');
      await _back(tester, endpoint);
      expect(find.byKey(_dialog), findsNothing);
      expect(find.byKey(endpoint), findsNothing);
    });

    testWidgets('edited, Back asks; Keep editing keeps the entry, Discard leaves', (tester) async {
      await _open(tester, '/einvoice-config');
      await _type(tester, endpoint, 'https://pa.example.com/upload');
      await _back(tester, endpoint);
      expect(find.byKey(_dialog), findsOneWidget);
      await _tapped(tester, find.byKey(_keep));
      expect(find.text('https://pa.example.com/upload'), findsOneWidget);
      await _back(tester, endpoint);
      await _tapped(tester, find.byKey(_discard));
      expect(find.byKey(endpoint), findsNothing);
    });

    testWidgets('saved, it is clean again', (tester) async {
      final money = await _open(tester, '/einvoice-config');
      await _type(tester, endpoint, 'https://pa.example.com/upload');
      await _type(tester, const ValueKey('einvoice-token'), 'Bearer s3cret');
      await tester.ensureVisible(find.byKey(const ValueKey('einvoice-save')));
      await _tapped(tester, find.byKey(const ValueKey('einvoice-save')));
      expect(money.einvoiceConfig['endpoint'], 'https://pa.example.com/upload');
      await _back(tester, endpoint);
      expect(find.byKey(_dialog), findsNothing);
      expect(find.byKey(endpoint), findsNothing);
    });
  });

  group('the online-payment providers', () {
    const field = ValueKey('pay-field-stripe-secret_key');

    testWidgets('unchanged, it leaves without a question', (tester) async {
      await _open(tester, '/payment-config');
      await _back(tester, field);
      expect(find.byKey(_dialog), findsNothing);
      expect(find.byKey(field), findsNothing);
    });

    testWidgets('a provider card edited, Back asks; Keep editing keeps it, Discard leaves', (tester) async {
      await _open(tester, '/payment-config');
      await _type(tester, field, 'sk_test_123');
      await _back(tester, field);
      expect(find.byKey(_dialog), findsOneWidget);
      await _tapped(tester, find.byKey(_keep));
      expect(find.byKey(field), findsOneWidget);
      expect(tester.widget<TextField>(find.descendant(of: find.byKey(field), matching: find.byType(TextField))).controller!.text,
          'sk_test_123');
      await _back(tester, field);
      await _tapped(tester, find.byKey(_discard));
      expect(find.byKey(field), findsNothing);
    });

    testWidgets('the card saved, the page is clean again', (tester) async {
      await _open(tester, '/payment-config');
      await _type(tester, field, 'sk_test_123');
      await tester.ensureVisible(find.byKey(const ValueKey('pay-save-stripe')));
      await _tapped(tester, find.byKey(const ValueKey('pay-save-stripe')));
      await _back(tester, field);
      expect(find.byKey(_dialog), findsNothing);
      expect(find.byKey(field), findsNothing);
    });
  });

  group('the repartition wizard', () {
    const title = ValueKey('wizard-title');

    testWidgets('unchanged, it leaves without a question', (tester) async {
      await _open(tester, '/money/repartition-wizard');
      await _back(tester, title);
      expect(find.byKey(_dialog), findsNothing);
      expect(find.byKey(title), findsNothing);
    });

    testWidgets('a cost typed, Back asks; Keep editing keeps it, Discard leaves', (tester) async {
      await _open(tester, '/money/repartition-wizard');
      await _type(tester, title, 'Internet');
      await _back(tester, title);
      expect(find.byKey(_dialog), findsOneWidget);
      await _tapped(tester, find.byKey(_keep));
      expect(find.descendant(of: find.byKey(title), matching: find.text('Internet')), findsOneWidget);
      await _back(tester, title);
      await _tapped(tester, find.byKey(_discard));
      expect(find.byKey(title), findsNothing);
    });

    testWidgets('leaving through the router asks as Back does', (tester) async {
      await _open(tester, '/money/repartition-wizard');
      await _type(tester, title, 'Internet');
      GoRouter.of(tester.element(find.byKey(title))).go('/money');
      await tester.pumpAndSettle();
      expect(find.byKey(_dialog), findsOneWidget);
      await _tapped(tester, find.byKey(_keep));
      expect(find.descendant(of: find.byKey(title), matching: find.text('Internet')), findsOneWidget);
    });

    testWidgets('once booked, the wizard closes without a question', (tester) async {
      final money = await _open(tester, '/money/repartition-wizard');
      await _type(tester, title, 'Internet');
      await _type(tester, const ValueKey('wizard-amount'), '100');
      await tester.ensureVisible(find.byKey(const ValueKey('wizard-book')));
      await _tapped(tester, find.byKey(const ValueKey('wizard-book')));
      expect(money.repartitions, hasLength(1));
      expect(find.byKey(_dialog), findsNothing);
      expect(find.byKey(title), findsNothing);
    });
  });

  group('the one-expense split (#5242)', () {
    const title = ValueKey('repartition-title');

    testWidgets('unchanged, it leaves without a question', (tester) async {
      await _open(tester, '/money/repartition');
      await _back(tester, title);
      expect(find.byKey(_dialog), findsNothing);
      expect(find.byKey(title), findsNothing);
    });

    testWidgets('a cost typed, Back asks; Keep editing keeps it, Discard leaves', (tester) async {
      await _open(tester, '/money/repartition');
      await _type(tester, title, 'Coffee');
      await _back(tester, title);
      expect(find.byKey(_dialog), findsOneWidget);
      await _tapped(tester, find.byKey(_keep));
      expect(find.text('Coffee'), findsOneWidget);
      await _back(tester, title);
      await _tapped(tester, find.byKey(_discard));
      expect(find.byKey(title), findsNothing);
    });

    testWidgets('leaving through the router asks as Back does', (tester) async {
      await _open(tester, '/money/repartition');
      await _type(tester, const ValueKey('repartition-amount'), '30');
      GoRouter.of(tester.element(find.byKey(title))).go('/money');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(_dialog), findsOneWidget);
      await _tapped(tester, find.byKey(_keep));
      expect(find.text('30'), findsOneWidget);
    });

    testWidgets('once booked, it closes without a question', (tester) async {
      await _open(tester, '/money/repartition');
      await _type(tester, title, 'Coffee');
      await _type(tester, const ValueKey('repartition-amount'), '30');
      await _tapped(tester, find.text('Next'));
      await _tapped(tester, find.byKey(const ValueKey('repartition-submit')));
      expect(find.byKey(_dialog), findsNothing);
      expect(find.byKey(title), findsNothing);
      expect(find.byKey(const ValueKey('repartition-submit')), findsNothing);
    });
  });
}
