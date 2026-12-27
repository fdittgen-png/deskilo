// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Regrouping invoices for a person with two joined records: an invoice stays with the record it was issued to, and the
// server regroups no invoices of two, so the sheet offers none over both.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/presentation/widgets/settlement_sheet.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/invoices.dart';

/// The box of the invoice [id] in the sheet.
Finder _pick(String id) => find.byKey(ValueKey('settlement-pick-$id'));

/// Opens the sheet in a business where the record gone went into Anna; [of] says to which record each open invoice was
/// issued.
Future<void> _open(WidgetTester tester, Map<String, String> of) async {
  const anna = Member(
    id: 'anna', workspaceId: 'ws-1', userId: 'user-anna', isAdmin: false, isOwner: false, status: MemberStatus.active,
  );
  final space = FakeWorkspaceRepository.withWorkspace()
    ..otherMembers.addAll([anna, anna.copyWith(id: 'gone', userId: '', joinedInto: 'anna')])
    ..memberNames = {'anna': 'Anna Berg', 'gone': 'Anna B.'};
  final DemoMoney money = await seededMoney(matched: false);
  final first = money.invoices.single;
  money.invoices
    ..clear()
    ..addAll([
      for (final MapEntry(:key, :value) in of.entries) first.copyWith(id: key, number: key, memberId: value, totalCents: 3000),
    ]);
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(
        builder: (context, ref, _) => TextButton(onPressed: () => showSettlementSheet(context, ref), child: const Text('go')),
      ),
    ),
    size: const Size(800, 1400),
    overrides: standardTestOverrides(workspace: space, money: money),
  );
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
}

/// Chooses the customer shown as [name].
Future<void> _choose(WidgetTester tester, String name) async {
  await tester.tap(find.byKey(const ValueKey('settlement-member')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('each record regroups its own invoices alone', (tester) async {
    await _open(tester, {'a1': 'anna', 'b1': 'gone', 'a2': 'anna', 'b2': 'gone'});
    await _choose(tester, 'Anna Berg');
    expect(_pick('a1'), findsOneWidget);
    expect(_pick('a2'), findsOneWidget);
    expect(_pick('b1'), findsNothing);
    expect(_pick('b2'), findsNothing);
    await _choose(tester, 'Anna B.');
    expect(_pick('b1'), findsOneWidget);
    expect(_pick('a1'), findsNothing);
  });

  testWidgets('one invoice of each record are not two of one customer', (tester) async {
    await _open(tester, {'a1': 'anna', 'b1': 'gone'});
    expect(find.text(AppLocalizationsEn().settlementNeedsTwo), findsOneWidget);
    expect(find.byKey(const ValueKey('settlement-member')), findsNothing);
  });
}
