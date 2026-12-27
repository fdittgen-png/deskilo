// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What one person is in a business, gathered from the features that keep each role: customer, member, teacher, employed and
// supplier. Only what the reader may see is read, so a role they may not see is neither shown nor hinted at.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderOrFamily;

import '../../core/privacy/recording_providers.dart';
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/settled_value.dart';
import '../../features/members/domain/employment.dart';
import '../../features/members/domain/employment_overview.dart' show EmploymentReach;
import '../../features/members/providers/employment_providers.dart';
import '../../features/money/domain/billing_customer.dart';
import '../../features/money/presentation/screens/money_view_data.dart';
import '../../features/money/providers/billing_customer_names.dart' show billingCustomersReadableProvider;
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/money/providers/former_member_providers.dart';
import '../../features/money/providers/supplier_providers.dart';
import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/domain/member.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The person [personId] of the business [workspaceId]: a member's id, which is also the id of a customer.
typedef PersonKey = ({String workspaceId, String personId});

/// The roles of one person as far as the reader may see them, and which of them the reader may add.
class PersonRoles {
  const PersonRoles._({
    required this.name,
    required this.member,
    required this.party,
    required this.facts,
    required this.teachers,
    required this.employment,
    required this.suppliers,
    required this.failed,
    required this.reading,
    required this.mayTeach,
    required this.mayEmploy,
    required this.maySupply,
  });

  /// What the pages call the person; empty while it is not known.
  final String name;

  /// The membership, over or not; null for a customer who never had one.
  final Member? member;

  /// The billing record, for who reads the customers.
  final BillingParty? party;

  /// Whether somebody who left is or can be a customer; null for anybody else and for who may not keep customers.
  final FormerMemberFacts? facts;

  /// The teacher records linked to the person, retired ones included.
  final List<SessionPractitioner> teachers;
  final Employment? employment;

  /// The suppliers in use the person also is.
  final List<Supplier> suppliers;

  /// The reads that failed, each with its error: said on the page, never taken for a missing role.
  final List<(ProviderOrFamily, Object)> failed;

  /// Whether something is still being read, and a role may be missing for that alone.
  final bool reading;

  /// Whether the reader may make the person a teacher, employ them or make them a supplier now.
  final bool mayTeach;
  final bool mayEmploy;
  final bool maySupply;

  /// Whether the membership runs.
  bool get isMember => _present(member);

  /// Whether the person is a customer in use without being a member.
  bool get isCustomer => _customer(member, party, facts);

  /// A billing record in use of somebody who is no member, or who left and stayed a customer.
  static bool _customer(Member? member, BillingParty? party, FormerMemberFacts? facts) => switch (party) {
    final party? => party.isCustomer && !party.archived && (!_left(member) || party.formerMember),
    null => facts?.record == FormerMemberRecord.live,
  };

  /// The terms of the employment that are not over.
  List<EmploymentTerm> get termsAhead => [
    for (final term in employment?.terms ?? const <EmploymentTerm>[])
      if (term.standing != EmploymentStanding.past) term,
  ];

  static bool _present(Member? m) => m != null && (m.status == MemberStatus.active || m.status == MemberStatus.paused);
  static bool _left(Member? m) => m?.status == MemberStatus.exited;

  /// Reads the roles of [who]; whatever the reader has no right or no function for is not asked for.
  static PersonRoles watch(WidgetRef ref, PersonKey who) => _RolesRead(ref, who).roles();
}

/// One reading of the roles of a person: each part asks for its own right before it reads.
class _RolesRead {
  _RolesRead(this.ref, this.who);

  final WidgetRef ref;
  final PersonKey who;
  final failed = <(ProviderOrFamily, Object)>[];
  bool _reading = false;

  late final bool _keep = ref.watch(keepsShownPeopleProvider);
  late final Set<WorkspacePermission> _rights = ref.watch(myPermissionsProvider);
  late final MoneyViewData _gates = MoneyViewData.gates(ref);

  /// One read as the server answered it last; a failed one is kept to be said.
  T? _read<T>(ProviderOrFamily provider, AsyncValue<T> value) {
    // #4414 kept: the section says it, through the shared banner
    if (value.hasError && !value.isLoading) failed.add((provider, value.error!));
    if (value.settled == null && value.isLoading) _reading = true;
    return value.settled;
  }

  /// The billing record of the person. The list that names the people is read too: one list for the page, so that a
  /// refresh reads it once.
  BillingParty? _party() {
    if (!ref.watch(billingCustomersReadableProvider)) return null;
    final list = billingCustomersWithOneTimeProvider(who.workspaceId);
    final all = _read(list, ref.watch(list).shownRead(keep: _keep));
    return all?.where((p) => p.subjectId == who.personId).firstOrNull;
  }

  /// Whether [member], who left, is or can be a customer.
  FormerMemberFacts? _facts(Member? member) {
    if (!PersonRoles._left(member) || member!.isKiosk || !ref.watch(mayKeepFormerMembersProvider)) return null;
    final of = formerMemberFactsProvider((workspaceId: who.workspaceId, memberId: who.personId));
    return _read(of, ref.watch(of));
  }

  /// The teachers of the business; null for who may not read them, and while they are not read.
  List<SessionPractitioner>? _teachers() {
    final on = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessions);
    if (!on || !_rights.contains(WorkspacePermission.manageServices)) return null;
    final list = sessionPractitionersProvider(who.workspaceId);
    return _read(list, ref.watch(list).shownRead(keep: _keep));
  }

  /// The employment of a member, as much of it as the reader sees.
  Employment? _employment() {
    if (ref.watch(employmentReachProvider(who.personId)) == EmploymentReach.none) return null;
    final of = employmentOfProvider((workspaceId: who.workspaceId, memberId: who.personId));
    return _read<Employment?>(of, ref.watch(of));
  }

  /// The suppliers in use the person is, and whether the reader may make them one: nobody is one yet, as far as is read.
  ({List<Supplier> mine, bool free}) _suppliers() {
    if (!_gates.supplierRecordOn) return (mine: const [], free: false);
    final linked = supplierPartyMembersProvider(who.workspaceId);
    final listed = suppliersProvider(who.workspaceId);
    final links = _read(linked, ref.watch(linked));
    final all = _read(listed, ref.watch(listed).shownRead(keep: _keep));
    if (links == null || all == null) return (mine: const [], free: false);
    final ids = {for (final l in links) if (l.memberId == who.personId) l.supplierId};
    return (
      mine: [for (final s in all) if (s.isActive && ids.contains(s.id)) s],
      free: ids.isEmpty && _gates.mayLinkSuppliers,
    );
  }

  /// All of it, with what the reader may add. Names are invented while the app is filmed: nobody gets a role by one.
  PersonRoles roles() {
    final members = _read(workspaceMembersProvider, ref.watch(workspaceMembersProvider));
    final member = members?.where((m) => m.id == who.personId).firstOrNull;
    final party = _party();
    final facts = _facts(member);
    final all = _teachers();
    final teachers = [for (final t in all ?? const <SessionPractitioner>[]) if (t.memberId == who.personId) t];
    final employment = member == null ? null : _employment();
    final suppliers = _suppliers();
    final adds = !ref.watch(recordingPrivacyProvider);
    final present = PersonRoles._present(member) && !member!.isKiosk;
    final names = ref.watch(memberNamesProvider).shownRead(keep: _keep).settled;
    return PersonRoles._(
      name: party?.displayName ?? names?[who.personId] ?? '',
      member: member,
      party: party,
      facts: facts,
      teachers: teachers,
      employment: employment,
      suppliers: suppliers.mine,
      failed: failed,
      reading: _reading,
      // the server links a teacher to an active member only, and one member is one teacher
      mayTeach: adds && present && member.status == MemberStatus.active && all != null && teachers.isEmpty &&
          _rights.contains(WorkspacePermission.manageMembers),
      mayEmploy: adds && present && ref.watch(changesEmploymentProvider) && _unemployed(employment),
      maySupply: adds && suppliers.free && (present || PersonRoles._customer(member, party, facts)),
    );
  }

  /// Whether the terms were read and none of them is still to end.
  static bool _unemployed(Employment? e) => e?.terms?.every((t) => t.standing == EmploymentStanding.past) ?? false;
}
