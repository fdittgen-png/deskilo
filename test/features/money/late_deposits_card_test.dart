// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- the deposits paid after their hold ended, on "Payments to match": each open one names the person, the
// service, the day, what arrived and for which deposit invoice; whoever manages the billing marks it refunded or kept as
// credit and it leaves the card; without that right the buttons are not offered; a failed read says so and asks again.
import 'package:deskilo/features/money/domain/late_deposits.dart';
import 'package:deskilo/features/money/presentation/invoicing/late_deposits_card.dart';
import 'package:deskilo/features/money/providers/late_deposit_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Port implements LateDepositPort {
  _Port({this.fails = false});

  bool fails;
  final List<(String, LateDepositOutcome)> settled = [];

  @override
  Future<List<LateDeposit>> list(String workspaceId) async {
    if (fails) throw StateError('unreadable');
    return [
      LateDeposit(
        depositId: 'd-1',
        memberName: 'Clara Dubois',
        serviceName: 'Massage',
        startsAt: DateTime.utc(2026, 12, 15, 9),
        number: 'F-ACPT-3',
        depositMinor: 1500,
        lateMinor: 1500,
        currency: 'EUR',
        state: settled.isEmpty ? LateDepositState.open : LateDepositState.keptAsCredit,
      ),
    ];
  }

  @override
  Future<void> settle(String workspaceId, {required String depositId, required LateDepositOutcome outcome}) async =>
      settled.add((depositId, outcome));
}

Future<void> _pump(WidgetTester tester, _Port port, {bool canSettle = true}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [lateDepositPortProvider.overrideWithValue(port)],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: LateDepositsCard(workspaceId: 'ws-1', canSettle: canSettle))),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('an open late deposit is kept as credit and leaves the card', (tester) async {
    final port = _Port();
    await _pump(tester, port);
    expect(find.textContaining('Clara Dubois'), findsOneWidget);
    expect(find.textContaining('F-ACPT-3'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('late-deposit-kept-d-1')));
    await tester.pumpAndSettle();
    expect(port.settled.single, ('d-1', LateDepositOutcome.keptAsCredit));
    expect(find.byKey(const ValueKey('late-deposits')), findsNothing);
  });

  testWidgets('without the right to manage the billing, no outcome is offered', (tester) async {
    await _pump(tester, _Port(), canSettle: false);
    expect(find.textContaining('Clara Dubois'), findsOneWidget);
    expect(find.byKey(const ValueKey('late-deposit-refunded-d-1')), findsNothing);
  });

  testWidgets('a failed read says so and asks again', (tester) async {
    final port = _Port(fails: true);
    await _pump(tester, port);
    expect(find.byKey(const ValueKey('late-deposits-failed')), findsOneWidget);
    port.fails = false;
    await tester.tap(find.byKey(const ValueKey('late-deposits-retry')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Clara Dubois'), findsOneWidget);
  });
}
