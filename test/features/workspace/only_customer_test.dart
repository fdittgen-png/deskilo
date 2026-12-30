// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever is only a customer of a business: the Demo keeps their row among the members as the server does, and the app
// counts, lists and offers them nowhere a member is.
import 'dart:io';

import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/data/supabase_workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/own_records.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, SupabaseClient;

void main() {
  /// The Demo with its business open, and a customer billed as "Atelier Plume" who never joined.
  Future<({DemoFixture demo, ProviderContainer container, String business, String customer})> open() async {
    final demo = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(demo))..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    final business = (await container.read(currentWorkspaceProvider.future))!.id;
    final customer = await container
        .read(billingCustomerRepositoryProvider)
        .create(business, const BillingPartyDraft(company: 'Atelier Plume', countryCode: 'FR'), requestId: 'plume');
    return (demo: demo, container: container, business: business, customer: customer);
  }

  test('the Demo answers the rows the server answers: a customer for who reads the customers, and for nobody else', () async {
    final policy = File('supabase/migrations/0821_billing_customers.sql').readAsStringSync();
    expect(
      policy,
      matches(RegExp(r"members_select on public\.members[^;]*status <> 'customer' or public\.billing_customers_readable\(")),
    );
    final rule = File('supabase/schema/functions/billing_customers_readable.sql').readAsStringSync();
    final asked = {for (final m in RegExp(r"has_permission\(p_workspace, '(\w+)'\)").allMatches(rule)) m.group(1)};
    expect({for (final right in customerReadingRights) right.wireName}, asked);

    final (:demo, :container, :business, :customer) = await open();
    final members = demo.workspaces;
    Future<MemberStatus?> statusRead() async =>
        (await members.fetchMembers(business)).where((m) => m.id == customer).firstOrNull?.status;
    final made = File('supabase/schema/functions/billing_customer_make.sql').readAsStringSync();
    expect(made, contains("null, false, '${MemberStatus.customer.name}', 'delegated', 0"));
    expect(await statusRead(), MemberStatus.customer);
    final everybody = (await members.fetchMembers(business)).where((m) => !m.isOnlyCustomer).map((m) => m.id).toList();
    members.myMember = members.myMember.copyWith(isOwner: false, isAdmin: false);
    expect(await statusRead(), isNull);
    expect((await members.fetchMembers(business)).map((m) => m.id), everybody, reason: 'nobody else is missing');
  });

  test('a customer is not among the members, and is found where one record is looked up', () async {
    final (demo: _, :container, business: _, :customer) = await open();
    final members = await container.read(workspaceMembersProvider.future);
    expect(members.any((m) => m.id == customer || m.isOnlyCustomer), isFalse);
    expect(members.withCustomers.where((m) => m.id == customer), hasLength(1));
    expect(members.withJoined.where((m) => m.id == customer), hasLength(1));
  });

  test('a customer who becomes a member is one of them, once', () async {
    final (demo: _, :container, :business, :customer) = await open();
    final customers = container.read(billingCustomerRepositoryProvider);
    final party = (await customers.fetch(business)).singleWhere((p) => p.subjectId == customer);
    final before = (await container.read(workspaceMembersProvider.future)).length;
    await customers.becomeMember(business, customer, expectedRevision: party.revision, requestId: 'joins');
    container.invalidate(workspaceMembersProvider);
    final members = await container.read(workspaceMembersProvider.future);
    expect(members, hasLength(before + 1));
    expect(members.withJoined.where((m) => m.id == customer).map((m) => m.status), [MemberStatus.active]);
  });

  test('the state of a customer is read as it is, and one the app does not know as paused', () {
    final repository = SupabaseWorkspaceRepository(SupabaseClient('http://localhost', 'none', authOptions: const AuthClientOptions(autoRefreshToken: false)));
    MemberStatus read(String status) => repository
        .memberFromRow({'id': 'm', 'workspace_id': 'w', 'user_id': null, 'is_admin': false, 'is_owner': false, 'status': status})
        .status;
    expect(read('customer'), MemberStatus.customer);
    expect(read('a state of tomorrow'), MemberStatus.paused);
  });

  test('the members are kept as they are where nobody is only a customer', () {
    const member = Member(id: 'm', workspaceId: 'w', userId: 'u', isAdmin: false, isOwner: false, status: MemberStatus.active);
    final all = [member];
    expect(ownRecordsOf(all), same(all));
    final kept = ownRecordsOf([member, member.copyWith(id: 'c', status: MemberStatus.customer)]);
    expect(kept.map((m) => m.id), ['m']);
    expect(kept.onlyCustomers.map((m) => m.id), ['c']);
  });
}
