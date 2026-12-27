// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Somebody who left as a member and is still a customer: the list, the record and the choice of a customer say that they
// were a member and until when; one who asks to come back is the customer they were, without that line.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/document_customers.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_payer_dialog.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart' show billingCustomersReadableProvider;
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A row of the server's list for somebody named Anna, with [more].
Map<String, Object?> _row(String id, Map<String, Object?> more) => {
  'subject_id': id,
  'revision': 1,
  'first_name': 'Anna',
  'last_name': id,
  ...more,
};

/// Left in March 2026.
final _left = BillingParty.fromJson(_row('Left', {'status': 'exited', 'former_member': true, 'left_on': '2026-03-14'}));

/// Left on a day the server does not know.
final _undated = BillingParty.fromJson(_row('Undated', {'status': 'exited', 'former_member': true, 'left_on': null}));

/// Left and asks to come back.
final _back = BillingParty.fromJson(_row('Back', {'status': 'pending', 'former_member': false, 'left_on': null}));

/// Somebody who left, as the list of the members holds them.
Member _exited(String id) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: 'user-$id',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.exited,
  subscriptionPct: 50,
);

void main() {
  testWidgets('money in is given to somebody who left only while they are a customer', (tester) async {
    final repo = FakeBillingCustomerRepository()..seed('ws-1', _left);
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showBankPayerDialog(context, workspaceId: 'ws-1'),
          child: const Text('open'),
        ),
      ),
      overrides: [
        ...standardTestOverrides(),
        billingCustomerRepositoryProvider.overrideWithValue(repo),
        billingCustomersReadableProvider.overrideWithValue(true),
        workspaceMembersProvider.overrideWith((ref) async => [_exited('Left'), _exited('Gone')]),
      ],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bank-payer-Left')), findsOneWidget);
    expect(find.text('Was a member until March 2026'), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-payer-Gone')), findsNothing);
  });

  test('who left is a customer and no member; who is here is a member', () {
    expect([_left, _undated, _back].map((p) => p.isCustomer), everyElement(isTrue));
    expect(_left.wasMember, (until: DateTime(2026, 3, 14)));
    expect(_undated.wasMember, (until: null));
    expect(_back.wasMember, isNull);
    expect(BillingParty.fromJson(_row('Here', {'status': 'active'})).isCustomer, isFalse);
    expect(_left.bookablePerson, isNull, reason: 'whoever left is booked into nothing');
  });

  test('a document offers them among the customers, with what they were', () {
    final offered = DocumentCustomers.of(
      parties: [_left, _back],
      names: const {},
      notBillable: const {},
      chosen: null,
      shownOf: (p) => (name: p.displayName, town: ''),
    );
    expect(offered.members, isEmpty);
    expect({for (final c in offered.customers) c.id: c.wasMember}, {'Left': (until: DateTime(2026, 3, 14)), 'Back': null});
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the list and the record say until when, at $width', (tester) async {
      tester.view.physicalSize = Size(width, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakeBillingCustomerRepository();
      await pumpApp(
        tester,
        const BillingCustomersScreen(),
        overrides: [...standardTestOverrides(), billingCustomerRepositoryProvider.overrideWithValue(repo)],
      );
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(tester.element(find.byType(BillingCustomersScreen)));
      final workspaceId = container.read(currentWorkspaceProvider).value!.id;
      for (final party in [_left, _undated, _back]) {
        repo.seed(workspaceId, party);
      }
      container.invalidate(billingCustomersProvider(workspaceId));
      await tester.pumpAndSettle();
      expect(find.textContaining('Was a member until March 2026'), findsOneWidget);
      expect(find.textContaining('Was a member'), findsNWidgets(2), reason: 'who asks to come back has no line');

      await tester.tap(find.byKey(const ValueKey('billing-customer-row-Left')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('billing-customer-was-member')), findsOneWidget);
      expect(find.byKey(const ValueKey('billing-customer-is-member')), findsNothing);
      expect(find.byKey(const ValueKey('billing-customer-archive')), findsOneWidget);
      expect(find.byKey(const ValueKey('billing-customer-make-member')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
