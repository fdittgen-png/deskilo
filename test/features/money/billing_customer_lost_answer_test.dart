// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Adding a billing customer when the answer of the save is lost, as a person
// meets it: the editor says the customer could not be saved and stays open,
// and they press Save again. The invariant: nothing proves the first save did
// not arrive, so the same content saved again first looks for the customer it
// made and is that customer when it is there; a create is sent again only when
// it is not, and other content is another customer.
import 'dart:io';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// The customers as a server whose answer can be lost on the way back: with
/// [loseAnswer] the next create is done and its answer never arrives.
class _Customers extends FakeBillingCustomerRepository {
  bool loseAnswer = false;

  @override
  Future<String> create(
    String workspaceId,
    BillingPartyDraft draft, {
    String? capacity,
  }) async {
    final id = await super.create(workspaceId, draft, capacity: capacity);
    if (loseAnswer) {
      loseAnswer = false;
      throw const SocketException('the answer was lost');
    }
    return id;
  }
}

const _company = ValueKey('billing-customer-company');
const _save = ValueKey('billing-customer-save');

Future<(_Customers, String)> _openEditor(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Customers();
  await pumpApp(
    tester,
    const BillingCustomersScreen(),
    overrides: [
      ...standardTestOverrides(),
      billingCustomerRepositoryProvider.overrideWithValue(repo),
    ],
  );
  await tester.pumpAndSettle();
  final workspace = ProviderScope.containerOf(
    tester.element(find.byType(BillingCustomersScreen)),
  ).read(currentWorkspaceProvider).value!;
  await tester.tap(find.byKey(const ValueKey('billing-customer-add')));
  await tester.pumpAndSettle();
  return (repo, workspace.id);
}

Future<void> _type(WidgetTester tester, String company) async {
  await tester.enterText(
    find.descendant(of: find.byKey(_company), matching: find.byType(EditableText)),
    company,
  );
  await tester.pump();
}

Future<void> _pressSave(WidgetTester tester) async {
  await tester.tap(find.byKey(_save));
  await tester.pumpAndSettle();
}

void main() {
  // A press that lands beside its button would prove nothing here.
  setUp(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);

  testWidgets('a save that arrived and whose answer was lost, saved again, '
      'is one customer', (tester) async {
    final (repo, ws) = await _openEditor(tester);
    await _type(tester, 'Nordlicht GmbH');
    repo.loseAnswer = true;
    await _pressSave(tester);
    expect(find.text(_en.billingCustomerSaveFailed), findsOneWidget);
    expect(find.byKey(_save), findsOneWidget, reason: 'the editor stays open');

    await _pressSave(tester);

    expect(repo.of(ws).map((p) => p.displayName), ['Nordlicht GmbH']);
    expect(find.byKey(_save), findsNothing, reason: 'the customer is saved');
    expect(find.text('Nordlicht GmbH'), findsOneWidget);
  });

  testWidgets('a save that never arrived, saved again, is sent again',
      (tester) async {
    final (repo, ws) = await _openEditor(tester);
    await _type(tester, 'Nordlicht GmbH');
    repo.failNext = const SocketException('no connection');
    await _pressSave(tester);
    expect(find.text(_en.billingCustomerSaveFailed), findsOneWidget);
    expect(repo.of(ws), isEmpty);

    await _pressSave(tester);

    expect(repo.of(ws).map((p) => p.displayName), ['Nordlicht GmbH']);
    expect(find.byKey(_save), findsNothing);
  });

  testWidgets('after a lost answer, other content is another customer',
      (tester) async {
    final (repo, ws) = await _openEditor(tester);
    await _type(tester, 'Nordlicht GmbH');
    repo.loseAnswer = true;
    await _pressSave(tester);

    await _type(tester, 'Nordlicht AG');
    await _pressSave(tester);

    expect(
      repo.of(ws).map((p) => p.displayName),
      ['Nordlicht GmbH', 'Nordlicht AG'],
    );
    expect(find.byKey(_save), findsNothing);
  });

  testWidgets('when the customers cannot be read after a lost answer, '
      'nothing is sent and the editor says so', (tester) async {
    final (repo, ws) = await _openEditor(tester);
    await _type(tester, 'Nordlicht GmbH');
    repo.loseAnswer = true;
    await _pressSave(tester);

    repo.failNext = const SocketException('no connection');
    await _pressSave(tester);

    expect(repo.of(ws), hasLength(1));
    expect(find.text(_en.billingCustomerSaveFailed), findsOneWidget);
    expect(find.byKey(_save), findsOneWidget);

    await _pressSave(tester);

    expect(repo.of(ws), hasLength(1));
    expect(find.byKey(_save), findsNothing);
  });
}
