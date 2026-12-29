// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Who can see my data" in the Demo: the people of a business who can read each kind of data of the person looking,
// taken from the same rows, roles and records the Demo's pages read, by the rules a server answers with.
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import '../../../app/desk_members/demo_employment.dart' show DemoEmployment;
import '../../../features/calendar/domain/calendar_repository.dart' show AccessMap;
import '../../../features/members/data/in_memory_client_records.dart';
import '../../../features/members/providers/client_record_providers.dart';
import '../../../features/members/providers/employment_providers.dart';
import '../../../features/workspace/domain/managed_access.dart';
import '../../../features/workspace/domain/member.dart';
import '../../../features/workspace/domain/workspace_feature.dart';
import '../../../features/workspace/domain/workspace_permission.dart';
import '../demo_fixture.dart';
import '../demo_spaces.dart';

/// Everybody but the person looking, each with the wire names of the rights they hold now.
extension type _Others(Map<String, Set<String>> held) {
  /// Those who hold one of [rights].
  List<String> holding(Set<WorkspacePermission> rights) => [
    for (final MapEntry(key: id, value: theirs) in held.entries)
      if (rights.any((right) => theirs.contains(right.wireName))) id,
  ];

  /// Those who can open records in which [writers] wrote. The practice makes no appointments: whoever administers the
  /// records opens them, and whoever wrote in them.
  List<String> openingRecordsOf(Set<String> writers) => [
    ...holding(const {WorkspacePermission.administerClientRecords}),
    for (final id in holding(const {WorkspacePermission.readClientRecords}))
      if (writers.contains(id) && !held[id]!.contains(WorkspacePermission.administerClientRecords.wireName)) id,
  ];
}

/// Those of [people] who keep the profile of [me], while it is kept for them.
List<String> _keepersOf(Member me, Iterable<Member> people) => [
  if (me.isManaged)
    for (final m in people)
      if (!m.isManaged && ManagedAccess.fromJson(me.managedAccess).allows(m)) m.id,
];

/// Who can see the data of the person looking at the Demo in the business [workspaceId]. A business the Demo does not
/// hold answers without anybody.
Future<AccessMap> demoWhoSeesMe(Ref ref, DemoFixture fixture, String workspaceId) async {
  final key = DemoSpaceKey.values.where((k) => k.id == workspaceId).firstOrNull;
  final business = fixture.workspaces.workspaces.where((w) => w.id == workspaceId).firstOrNull;
  if (key == null || business == null) return AccessMap.empty;
  final space = fixture.space(key);
  final me = space.workspaces.myMember;
  final features = effectiveFeatures(resolveEnabledFeatures(business.featureFlags), country: business.countryCode);
  final others = _Others({
    for (final p in space.workspaces.deciders(business, space.roles.grantedTo))
      if (p.id != me.id) p.id: p.rights,
  });
  // everything is taken before the wait: the provider may be built again meanwhile
  final employment = features.contains(WorkspaceFeature.employees) ? ref.read(employmentRepositoryProvider) : null;
  final records = features.contains(WorkspaceFeature.clientRecords) ? ref.read(clientRecordRepositoryProvider) : null;
  final writers = records is InMemoryClientRecords ? records.writersAbout(workspaceId, me.id) : null;
  final given = fixture.stores.home.billingAccess.holdersOf(workspaceId, me.id);
  final employed = employment is DemoEmployment && (await employment.employees(workspaceId)).contains(me.id);
  return AccessMap(
    finances: others.holding(const {WorkspacePermission.viewFinances, WorkspacePermission.issueInvoices}),
    membersAdmin: others.holding(const {WorkspacePermission.manageMembers}),
    negotiations: others.holding(const {WorkspacePermission.viewNegotiations, WorkspacePermission.manageNegotiations}),
    profile: _keepersOf(me, space.workspaces.otherMembers),
    personal: others.holding(const {
      WorkspacePermission.viewPersonalData,
      WorkspacePermission.issueInvoices,
      WorkspacePermission.managePrivacy,
    }),
    pay: employed ? others.holding(const {WorkspacePermission.viewPay, WorkspacePermission.managePay}) : null,
    clientRecords: writers == null ? null : others.openingRecordsOf(writers),
    billingDocuments: given.isEmpty ? null : given,
  );
}
