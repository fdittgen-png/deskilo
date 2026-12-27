// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of a member in a business where somebody is there twice, for the tests of joining records.
import 'package:deskilo/core/demo/data/demo_record_joinings.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/parties/record_joining.dart';
import 'package:deskilo/features/members/presentation/screens/member_page.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Taps [what] and lets the page settle.
Future<void> tapAndSettle(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.tap(what);
  await tester.pumpAndSettle();
}

/// The joinings of a test, whose answers get lost while [lost] gives a failure.
class _Joinings extends DemoRecordJoinings {
  _Joinings({required super.recordOf, required this.lost, required this.separationLost, super.now}) : super(me: 'me');

  final AppFailure? Function() lost;
  final AppFailure? Function() separationLost;

  @override
  Future<RecordJoined> join(
    String workspaceId, {
    required String stays,
    required String goes,
    required String revision,
    required String requestId,
  }) async {
    final done = await super.join(workspaceId, stays: stays, goes: goes, revision: revision, requestId: requestId);
    if (lost() case final failure?) throw failure;
    return done;
  }

  @override
  Future<void> separate(String workspaceId, {required String joiningId, required String requestId}) async {
    await super.separate(workspaceId, joiningId: joiningId, requestId: requestId);
    if (separationLost() case final failure?) throw failure;
  }
}

/// Anna, a member, and the customers c-1, who is Anna too, and c-2, a company; Flo is the reader.
class JoinKit {
  JoinKit({
    this.annaFields = const {'city': 'Lyon', 'email': 'anna@example.org'},
    this.customerFields = const {'city': 'Paris', 'email': 'anna@example.org'},
    this.moves = const {},
    this.invoices = 0,
    this.rights,
    this.flags = const {'billingCustomers': true},
    this.name = 'Anna Berg',
  });

  Map<String, String> annaFields;
  Map<String, String> customerFields;
  final Map<String, int> moves;
  final int invoices;
  final Set<WorkspacePermission>? rights;
  final Map<String, dynamic> flags;
  final String name;

  /// Thrown after a joining was done, as when its answer gets lost.
  AppFailure? failAfterJoin;

  /// The same after a separation.
  AppFailure? failAfterSeparate;

  late final DemoRecordJoinings joinings = _Joinings(
    lost: () => failAfterJoin,
    separationLost: () => failAfterSeparate,
    now: () => DateTime.utc(2026, 12, 24, 10),
    recordOf: (_, id) => (
      number: switch (id) { 'anna' => '7', 'c-1' => '12', _ => '20' },
      fields: switch (id) { 'anna' => annaFields, 'c-1' => customerFields, _ => const {'company': 'Lumi'} },
      moves: id == 'c-1' ? moves : const {},
      invoices: id == 'c-1' ? invoices : 0,
      pastClasses: 0,
      hasLogin: id == 'anna',
      isMember: id == 'anna',
      worksHere: false,
    ),
  );

  /// Opens the page of Anna, or the pages of [router], for the owner.
  Future<void> pump(
    WidgetTester tester, {
    GoRouter? router,
    double width = 768,
    double height = 2400,
    ThemeData? theme,
    Locale? locale,
    List<Override> overrides = const [],
  }) async {
    const anna = Member(
      id: 'anna',
      workspaceId: 'ws-1',
      userId: 'user-anna',
      isAdmin: false,
      isOwner: false,
      status: MemberStatus.active,
      memberNumber: '7',
    );
    final space = FakeWorkspaceRepository.withWorkspace(featureFlags: flags)
      ..myMember = anna.copyWith(id: 'me', userId: 'user-1', isOwner: true, isAdmin: true, memberNumber: '1')
      ..otherMembers.add(anna)
      ..memberNames = {'me': 'Flo', 'anna': name};
    final customers = FakeBillingCustomerRepository()
      ..seed('ws-1', const BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(firstName: 'Anna', lastName: 'Berg', city: 'Paris')))
      ..seed('ws-1', const BillingParty(subjectId: 'c-2', revision: 1, draft: BillingPartyDraft(company: 'Lumi')));
    await pumpApp(
      tester,
      router == null ? const MemberPage(memberId: 'anna') : null,
      router: router,
      size: Size(width, height),
      theme: theme,
      locale: locale,
      overrides: [
        ...standardTestOverrides(workspace: space, recordJoinings: joinings),
        billingCustomerRepositoryProvider.overrideWithValue(customers),
        myPermissionsProvider.overrideWithValue(rights ?? WorkspacePermission.values.toSet()),
        ...overrides,
      ],
    );
    await tester.pumpAndSettle();
  }
}
