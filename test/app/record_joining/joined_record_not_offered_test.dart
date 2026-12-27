// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A record that was joined into another is nobody to choose any more, where people are offered by their names; what was
// written for it before keeps its name.
import 'package:deskilo/app/till_wiring.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/features/money/presentation/standalone/document_buyer.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/sessions/presentation/practitioner_engagement_dialog.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Shows what [read] answers in a business where the record gone went into Anna.
Future<T> _seen<T>(WidgetTester tester, T Function(WidgetRef ref) read) async {
  const anna = Member(
    id: 'anna', workspaceId: 'ws-1', userId: 'user-anna', isAdmin: false, isOwner: false, status: MemberStatus.active,
  );
  final space = FakeWorkspaceRepository.withWorkspace(featureFlags: const {'billingCustomers': true})
    ..myMember = anna.copyWith(id: 'me', userId: 'user-1', isOwner: true, isAdmin: true)
    ..otherMembers.addAll([anna, anna.copyWith(id: 'gone', userId: '', joinedInto: 'anna')])
    ..memberNames = {'me': 'Flo', 'anna': 'Anna Berg', 'gone': 'Anna B.'};
  late T seen;
  await pumpApp(
    tester,
    Scaffold(
      body: Consumer(builder: (context, ref, _) {
        ref.watch(workspaceMembersProvider);
        seen = read(ref);
        return TextButton(
          onPressed: () => showEngagementDialog(
            context, workspaceId: 'ws-1', today: DateTime(2026, 12, 24), check: (_) => null,
          ),
          child: const Text('open'),
        );
      }),
    ),
    size: const Size(768, 1600),
    overrides: [
      ...standardTestOverrides(workspace: space),
      tillCustomersFromApp,
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
    ],
  );
  await tester.pumpAndSettle();
  return seen;
}

void main() {
  testWidgets('the till sells to the record that stays, and still names the other on a sale of before', (tester) async {
    final people = await _seen(tester, (ref) => ref.watch(tillCustomersProvider('ws-1')));
    expect({for (final c in people.requireValue) c.name: c.offered}, {'Anna B.': false, 'Anna Berg': true, 'Flo': true});
  });

  testWidgets('no document is made out to a joined record', (tester) async {
    final people = await _seen(tester, (ref) => documentCustomers(ref, const [], 'gone'));
    expect([for (final m in people.members) m.id], ['anna', 'me']);
    expect(people.chosen!.name, 'Anna B.', reason: 'a document of before keeps the name of its customer');
  });

  testWidgets('nobody is engaged under a joined record', (tester) async {
    await _seen(tester, (_) => null);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('practitioner-engagement-kind-employee')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('practitioner-engagement-member')));
    await tester.pumpAndSettle();
    expect(find.text('Anna Berg'), findsWidgets);
    expect(find.text('Anna B.'), findsNothing);
  });
}
