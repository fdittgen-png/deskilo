// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2597 -- the in-memory half of WorkspaceMembers: moved verbatim out of the part
// files; the state it reads is `FakeWorkspaceState`.
import 'dart:async';

import 'package:deskilo/features/workspace/domain/invitation_answer.dart';
import 'package:deskilo/features/workspace/domain/invite_uri.dart';
import 'package:deskilo/features/workspace/domain/membership_repository.dart';
import 'package:deskilo/features/workspace/domain/new_member_defaults.dart';
import 'package:deskilo/features/workspace/domain/overage_policy.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show easAddressRefusal;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../parties/joined_records.dart';
import 'demo_answered_requests.dart';
import 'demo_feature_gate.dart';
import 'demo_workspace_domain.dart';
import 'fake_workspace_state.dart';

mixin FakeWorkspaceMembers on FakeWorkspaceState
    implements MembershipRepository {
  /// Mirrors the server rules (0051): admins mint member invites, only
  /// owners mint admin invites.
  @override
  Future<String> createInvitation(
    String workspaceId, {
    required bool isAdmin,
    String firstName = '',
    String lastName = '',
    String? memberId,
    bool alsoProd = false,
  }) async {
    if (isAdmin && !myMember.isOwner) {
      throw const PostgrestException(
          message: 'only owners may invite admins', code: DkCode.dkn01);
    }
    if (!isAdmin && !myMember.isAdmin) {
      throw const PostgrestException(
          message: 'only admins may invite members', code: DkCode.dkn01);
    }
    final code = 'INVITE${nextInviteCode++}Z';
    mintedInvitations.add((
      code: code,
      isAdmin: isAdmin,
      firstName: firstName,
      lastName: lastName,
      memberId: memberId,
      alsoProd: alsoProd,
    ));
    return code;
  }

  @override
  Future<void> decideMemberJoin(
    String memberId, {
    required bool approve,
    String comment = '',
    String? expectedAccount,
  }) async {
    joinDecisions[memberId] = approve;
    joinComments[memberId] = comment;
    if (await decideJoinRequest?.call(memberId, approve: approve) ?? false) return;
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i != -1) {
      otherMembers[i] = otherMembers[i].copyWith(
        status: approve ? MemberStatus.active : MemberStatus.exited,
      );
    }
    if (myMember.id == memberId) {
      myMember = myMember.copyWith(
        status: approve ? MemberStatus.active : MemberStatus.exited,
      );
    }
  }

  @override
  Future<String> joinWorkspace(String inviteCode) async {
    final invitation = mintedInvitations
        .where((i) => i.code == inviteCode)
        .firstOrNull;
    var joinAsAdmin = false;
    if (invitation != null) {
      if (!redeemedInvitations.add(inviteCode)) {
        throw StateError('invalid invite code');
      }
      joinAsAdmin = invitation.isAdmin;
    } else if (inviteCode != 'GOODCODE22') {
      throw StateError('invalid invite code');
    }
    final workspace = Workspace(
      id: 'ws-joined-${nextId++}',
      rolePermissions: everydayMatrix(),
      name: 'Joined Space',
      countryCode: 'DE',
      currencyCode: 'EUR',
      timezone: 'Europe/Berlin',
      inviteCode: inviteCode,
    );
    workspaces.add(workspace);
    if (joinsArePending) {
      // Server truth since 0052: the joined membership awaits validation.
      myMember = myMember.copyWith(
        workspaceId: workspace.id,
        status: MemberStatus.pending,
        isAdmin: joinAsAdmin,
        isOwner: false,
      );
    }
    return workspace.id;
  }

  @override
  Future<InvitationAnswer> previewInvitation(String inviteCode) async {
    previewCalls++;
    return invitationState(inviteCode.trim().toUpperCase());
  }

  @override
  Future<InvitationAnswer> joinByInvitation(String inviteCode) async {
    joinByInvitationCalls++;
    final code = inviteCode.trim().toUpperCase();
    final before = invitationState(code);
    if (before.state != InvitationState.valid) return before;
    final id = await joinWorkspace(code);
    joinedByCode[code] = id;
    final status = myMember.workspaceId == id
        ? myMember.status
        : MemberStatus.active;
    return InvitationAnswer(
      status == MemberStatus.pending
          ? InvitationState.joinedPending
          : InvitationState.joinedActive,
      workspaceId: id,
      workspaceName: 'Joined Space',
      environment: 'dev',
      offeredRole: before.offeredRole,
      memberStatus: status,
    );
  }

  @override
  Future<void> setInvitationTemplate(
    String workspaceId,
    String template,
  ) async {
    lastInvitationTemplate = template;
    final i = workspaces.indexWhere((w) => w.id == workspaceId);
    if (i != -1) {
      workspaces[i] = workspaces[i].copyWith(invitationTemplate: template);
    }
  }

  @override
  Future<Member?> fetchMyMember(String workspaceId) async =>
      [
        myMember,
        ...extraMyMemberships,
      ].where((m) => m.workspaceId == workspaceId).firstOrNull ??
      myMember.copyWith(workspaceId: workspaceId);

  /// Whether [memberId] was a member here and left.
  bool hasLeft(String memberId) =>
      [myMember, ...otherMembers].any((m) => m.id == memberId && m.status == MemberStatus.exited);

  /// Whether [memberId] is a person the business has on record, active or paused; a kiosk is none.
  bool isOnRecord(String memberId) => [myMember, ...otherMembers].any(
    (m) =>
        m.id == memberId && !m.isKiosk && (m.status == MemberStatus.active || m.status == MemberStatus.paused),
  );

  /// The name [memberId] goes by: their account's, or the one the business keeps for them; empty when it knows none.
  String nameOf(String memberId) =>
      memberNames[memberId] ??
      otherMembers.where((m) => m.id == memberId).firstOrNull?.managedIdentity.fullName ??
      '';

  @override
  Future<Map<String, String>> fetchMemberNames(String workspaceId) async => {
    ...memberNames,
    // #887 — a managed member is named from its identity, as the
    // server does; one whose identity the Demo left empty keeps the name it was seeded with.
    for (final m in otherMembers)
      if (m.isManaged) m.id: m.managedIdentity.fullName.isEmpty ? nameOf(m.id) : m.managedIdentity.fullName,
    // the row of a customer carries no name: what they are billed as stands in their billing record alone
    for (final m in _customersFor(workspaceId)) m.id: memberNames[m.id] ?? '',
  };
  /// The people with a login who hold rights in [workspace], each with the wire names of the rights they hold now;
  /// [granted] is what the business's own roles add for a member. Somebody not active holds none.
  List<({String id, String name, Set<String> rights})> deciders(
    Workspace? workspace,
    Set<WorkspacePermission> Function(String memberId) granted,
  ) => [
    for (final m in [myMember, ...otherMembers])
      if (!m.isManaged)
        (
          id: m.id,
          name: memberNames[m.id] ?? '',
          rights: {for (final p in effectivePermissions(m, workspace, custom: granted(m.id))) p.wireName},
        ),
  ];
  @override
  Future<Map<String, String>> fetchMemberEmails(String workspaceId) async =>
      (myMember.isAdmin || myMember.isOwner) &&
          myMember.status == MemberStatus.active
      ? Map.of(memberEmails)
      : const {};
  @override
  Future<List<Member>> fetchMembers(String workspaceId) async => [
    myMember,
    for (final m in otherMembers)
      if (joinedInto[m.id] case final into?) m.copyWith(joinedInto: into) else m,
    ..._customersFor(workspaceId),
  ];

  /// The rows of those who are only a customer of [workspaceId], a joined one with the record it went into. As on the
  /// server, only whoever may read the customers finds them among the members; everybody else gets none.
  Iterable<Member> _customersFor(String workspaceId) {
    if (!_readsCustomers(workspaceId)) return const [];
    final kept = {for (final m in customerRows(workspaceId)) m.id: m};
    // a record that was joined keeps its row, also where no list of customers is wired
    for (final id in joinedInto.keys) {
      kept[id] ??= customerOnlyRow(id, workspaceId);
    }
    return [
      for (final m in kept.values)
        if (memberRow(m.id) == null) m.copyWith(joinedInto: joinedInto[m.id]),
    ];
  }

  /// The records joined into another, each with the one it went into.
  final Map<String, String> joinedInto = {};

  /// The records joined into the person's own, as the server answers them: also those not among the members they read.
  Future<JoinedRecords> fetchMyJoinedRecords(String workspaceId) async {
    final me = (await fetchMyMember(workspaceId))?.id;
    final mine = JoinedRecords(joinedInto).recordsOf(me ?? '');
    return JoinedRecords({
      for (final MapEntry(key: goes, value: stays) in joinedInto.entries)
        if (mine.contains(stays)) goes: stays,
    });
  }

  /// Whether the person holds one of the rights the server asks for before it shows a customer's record.
  bool _readsCustomers(String workspaceId) => effectivePermissions(
    myMember,
    workspaces.where((w) => w.id == workspaceId).firstOrNull,
  ).any(customerReadingRights.contains);

  @override
  Future<List<Member>> fetchMyMembers() async => [
    myMember,
    ...extraMyMemberships,
  ];
  @override
  Future<void> updateMemberSubscription(String memberId, int pct, {String? requestId}) async {
    if (pct < 0 || pct > 100) throw StateError('pct out of range');
    if (myMember.id == memberId) {
      myMember = myMember.copyWith(subscriptionPct: pct);
      return;
    }
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i >= 0) {
      otherMembers[i] = otherMembers[i].copyWith(subscriptionPct: pct);
    }
  }

  @override
  Future<void> updateMemberOveragePolicy(
    String memberId,
    OveragePolicy policy,
  ) async {
    if (myMember.id == memberId) {
      myMember = myMember.copyWith(overagePolicy: policy);
      return;
    }
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i >= 0) {
      otherMembers[i] = otherMembers[i].copyWith(overagePolicy: policy);
    }
  }

  @override
  Future<void> setMemberReservationLimit(String memberId, int? limit) async {
    if (myMember.id == memberId) {
      throw StateError('cannot set your own reservation limit');
    }
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i >= 0) {
      otherMembers[i] = otherMembers[i].copyWith(maxActiveReservations: limit);
    }
  }

  @override
  Future<void> setMemberCustomerCapacity(
    String memberId,
    String? capacity,
  ) async {
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i >= 0) {
      otherMembers[i] = otherMembers[i].copyWith(customerCapacity: capacity);
    }
  }

  @override
  Future<void> setMemberEInvoiceAddress(
    String memberId, {
    required String endpointId,
    required String endpointScheme,
    required String subdivision,
  }) async {
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i >= 0) {
      // #4501 (0989) -- a scheme of the list and an identifier of its form; the stored address is kept as it is
      final refusal = easAddressRefusal(
        endpointScheme,
        endpointId,
        storedScheme: otherMembers[i].einvoiceEndpointScheme,
        storedIdentifier: otherMembers[i].einvoiceEndpointId,
      );
      if (refusal != null) {
        throw PostgrestException(
          message: 'the e-invoicing address is not of a scheme of the list',
          code: DkCode.dkl02,
          details: '{"reason": "${refusal.name}"}',
        );
      }
      otherMembers[i] = otherMembers[i].copyWith(
        einvoiceEndpointId: endpointId.trim(),
        einvoiceEndpointScheme: endpointScheme.trim().toUpperCase(),
        billingSubdivision: subdivision.trim().toUpperCase(),
      );
    }
  }

  @override
  Future<void> setMemberVatTreatment(
    String memberId,
    String treatment,
    String reason,
  ) async {
    // the usual treatment comes back whatever is off
    if (treatment != 'auto') {
      demoRequireFeature(this, WorkspaceFeature.vatCounterparty, right: WorkspacePermission.issueInvoices);
    }
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i >= 0) {
      otherMembers[i] = otherMembers[i].copyWith(
        vatTreatment: treatment,
        vatExemptionReason: reason,
      );
    }
  }

  @override
  Future<void> setMemberSimultaneousLimit(String memberId, int? limit) async {
    // #628 — the 0119 RPC mirrors 0044's governance: never for oneself.
    if (myMember.id == memberId) {
      throw StateError('cannot set your own simultaneous limit');
    }
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i >= 0) {
      otherMembers[i] = otherMembers[i].copyWith(
        maxSimultaneousReservations: limit,
      );
    }
  }

  @override
  Future<void> setMemberLevelPermission(
    String memberId, {
    required bool allowed,
  }) async {
    // the permission is taken back whatever is off
    if (allowed) {
      demoRequireFeature(this, WorkspaceFeature.levelBooking, right: WorkspacePermission.manageReservations);
    }
    levelPermissions[memberId] = allowed;
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i != -1) {
      otherMembers[i] = otherMembers[i].copyWith(canReserveLevel: allowed);
    }
  }

  @override
  Future<void> setMemberKiosk(String memberId, {required bool isKiosk}) async {
    final member = memberRow(memberId);
    demoRequireRight(this, WorkspacePermission.operateKiosk);
    if (member?.isOwner ?? false) throw const PostgrestException(message: 'the owner cannot be a kiosk');
    // giving the wall tablet back works with the switch off too
    if (isKiosk) {
      demoRequireFeature(this, WorkspaceFeature.kioskMode, right: WorkspacePermission.operateKiosk);
    }
    if ((member?.coOwner ?? CoOwnerStatus.none) != CoOwnerStatus.none) {
      throw const PostgrestException(message: 'a co-owner cannot be a kiosk');
    }
    if (myMember.id == memberId) {
      myMember = myMember.copyWith(isKiosk: isKiosk);
      return;
    }
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i >= 0) {
      otherMembers[i] = otherMembers[i].copyWith(isKiosk: isKiosk);
    }
  }

  @override
  Future<void> setInvitationTemplates(
    String workspaceId,
    Map<String, String> templates,
  ) async {
    final i = workspaces.indexWhere((w) => w.id == workspaceId);
    if (i < 0) return;
    workspaces[i] = workspaces[i].copyWith(
      invitationTemplates: {
        for (final entry in templates.entries)
          if (entry.value.trim().isNotEmpty) entry.key: entry.value.trim(),
      },
    );
  }

  @override
  Future<void> setCoOwner(String memberId, CoOwnerStatus status) async {
    // an appointment is taken back whatever is off
    if (status != CoOwnerStatus.none) {
      demoRequireFeature(this, WorkspaceFeature.coOwner, ownerOnly: true);
    }
    // Server contract (0058): active co-owners also become admins.
    Member patch(Member m) => m.copyWith(
      coOwner: status,
      isAdmin: status == CoOwnerStatus.active || m.isAdmin,
    );
    if (myMember.id == memberId) {
      myMember = patch(myMember);
      return;
    }
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i >= 0) otherMembers[i] = patch(otherMembers[i]);
  }

  @override
  Future<void> activateCoOwner(String memberId) async {
    Member promote(Member m) =>
        m.copyWith(isOwner: true, isAdmin: true, coOwner: CoOwnerStatus.none);
    if (myMember.id == memberId) {
      myMember = promote(myMember);
      return;
    }
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i >= 0) otherMembers[i] = promote(otherMembers[i]);
  }

  @override
  Future<void> unsetMyKiosk(String workspaceId) async {
    // Server contract (0056): only an actual kiosk membership reverts.
    if (!myMember.isKiosk || myMember.workspaceId != workspaceId) {
      throw const PostgrestException(message: 'not a kiosk of this workspace');
    }
    myMember = myMember.copyWith(isKiosk: false);
  }

  @override
  Future<void> requestRoleChange(
    String workspaceId, {
    required String memberId,
    required bool makeAdmin,
    required String requestId,
  }) async {
    final asked = (workspaceId, memberId, makeAdmin);
    if (_roleChanges.answerTo(requestId, asked) != null) return;
    lastRoleChange = asked;
    _roleChanges.keep(requestId, asked, memberId);
  }

  /// The role changes asked for, by the request of each.
  final _roleChanges = DemoAnsweredRequests<String>();

  @override
  Future<NewMemberDefaults> fetchNewMemberDefaults(String workspaceId) async =>
      newMemberDefaults[workspaceId] ?? const NewMemberDefaults();
  @override
  Future<void> setNewMemberDefaults(
    String workspaceId,
    NewMemberDefaults defaults,
  ) async {
    newMemberDefaults[workspaceId] = defaults;
  }

  /// Sets the status on the row of the member; what a request id means is kept in FakeMemberTerms.
  @override
  Future<void> updateMemberStatus(String memberId, MemberStatus status, {String? requestId}) async {
    if (myMember.id == memberId) {
      myMember = myMember.copyWith(status: status);
      return;
    }
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i >= 0) otherMembers[i] = otherMembers[i].copyWith(status: status);
  }

  InvitationAnswer invitationState(String code) {
    final fixed = invitationAnswers[code];
    if (fixed != null) return fixed;
    final joined = joinedByCode[code];
    if (joined != null) {
      return InvitationAnswer(
        InvitationState.alreadyMember,
        workspaceId: joined,
        workspaceName: 'Joined Space',
        memberStatus: myMember.workspaceId == joined
            ? myMember.status
            : MemberStatus.active,
      );
    }
    final minted = mintedInvitations.where((i) => i.code == code).firstOrNull;
    if (minted != null && redeemedInvitations.contains(code)) {
      return const InvitationAnswer(InvitationState.wrongAccount);
    }
    if (minted == null && code != 'GOODCODE22') {
      return const InvitationAnswer(InvitationState.invalid);
    }
    final plan = newMemberPlan?.call();
    return InvitationAnswer(
      InvitationState.valid,
      planPct: plan?.pct,
      planMonthMinor: plan?.minor,
      currencyCode: plan?.currency,
      workspaceName: 'Joined Space',
      environment: 'dev',
      offeredRole: minted?.isAdmin ?? false
          ? InviteRole.admin
          : InviteRole.user,
      requiresApproval: true,
    );
  }
}
