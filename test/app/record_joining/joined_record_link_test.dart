// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An old address of a record that was joined into another says so and leads to the one that stays.
import 'package:deskilo/app/desk_members/member_record.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/features/members/presentation/screens/member_page.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_customer_actions.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _said = find.text(_en.recordWentInto('Anna Berg'));
final _open = find.byKey(const ValueKey('record-went-into-open'));

/// Opens [at] in a business where the record gone went into Anna, or where [seen] is false and the reader reads neither;
/// returns the addresses the pages opened.
Future<List<String>> _pump(WidgetTester tester, String at, {bool seen = true}) async {
  const anna = Member(
    id: 'anna', workspaceId: 'ws-1', userId: 'user-anna', isAdmin: false, isOwner: false, status: MemberStatus.active,
  );
  final space = FakeWorkspaceRepository.withWorkspace(featureFlags: const {'billingCustomers': true, 'memberPage': true})
    ..myMember = anna.copyWith(id: 'me', userId: 'user-1', isOwner: true, isAdmin: true)
    ..memberNames = {'me': 'Flo', if (seen) 'anna': 'Anna Berg'};
  if (seen) space.otherMembers.addAll([anna, anna.copyWith(id: 'gone', userId: '', joinedInto: 'anna')]);
  final customers = FakeBillingCustomerRepository()
    ..seed('ws-1', const BillingParty(subjectId: 'anna', revision: 1, draft: BillingPartyDraft(firstName: 'Anna', lastName: 'Berg')));
  final went = <String>[];
  /// The page [child], whose address is kept in the answer.
  Widget seenAt(GoRouterState state, Widget child) {
    went.add('${state.uri}');
    return child;
  }

  final router = GoRouter(initialLocation: at, routes: [
    GoRoute(path: '/member/:id', builder: (_, s) => seenAt(s, MemberPage(memberId: s.pathParameters['id']!))),
    GoRoute(path: '/members/:id', builder: (_, s) => seenAt(s, MemberRecord(memberId: s.pathParameters['id']!))),
    GoRoute(path: '/invoices/customer/:id', builder: (_, s) => seenAt(s, CustomerRecord(customerId: s.pathParameters['id']!))),
    GoRoute(
      path: '/invoices/to-match/:id',
      builder: (_, s) => seenAt(s, CustomerPaymentsToMatch(customerId: s.pathParameters['id']!)),
    ),
    GoRoute(path: '/money/customers', builder: (_, s) => seenAt(s, const BillingCustomersScreen())),
  ]);
  addTearDown(router.dispose);
  await pumpApp(tester, null, router: router, size: const Size(768, 1600), overrides: [
    ...standardTestOverrides(workspace: space),
    billingCustomerRepositoryProvider.overrideWithValue(customers),
  ]);
  await tester.pumpAndSettle();
  return went;
}

void main() {
  for (final (page, at, to) in [
    ('of a member', '/member/gone', '/member/anna'),
    ('of a member with tabs', '/members/gone', '/members/anna'),
    ('of a customer', '/money/customers?customer=gone', '/money/customers?customer=anna'),
    // Anna has no invoice here, so her own page is the one that can be read
    ('of the invoices of a customer', '/invoices/customer/gone', '/member/anna'),
    ('of the payments of a customer', '/invoices/to-match/gone', '/member/anna'),
  ]) {
    testWidgets('the old page $page says where the record went and leads there with one tap', (tester) async {
      final went = await _pump(tester, at);
      expect(_said, findsOneWidget);
      expect(went.toSet(), {at}, reason: 'nobody is sent on without a word');
      await tester.tap(_open);
      await tester.pumpAndSettle();
      // a page pushed over this one builds this one again after it
      expect(went.toSet(), {at, to});
      expect(_said, findsNothing);
    });
  }

  testWidgets('who may not read the record gets the answer of a record that is not there', (tester) async {
    await _pump(tester, '/invoices/customer/gone', seen: false);
    expect(find.byKey(const ValueKey('search-record-unreadable')), findsOneWidget);
    expect(_open, findsNothing);
  });
}
