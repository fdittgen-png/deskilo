// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2597 -- the in-memory half of ManagedIdentity: moved verbatim out of the part
// files; the state it reads is `FakeWorkspaceState`.
import 'dart:async';

import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/workspace/domain/managed_identity_repository.dart';

import 'demo_answered_requests.dart';
import 'demo_feature_gate.dart';
import 'demo_workspace_domain.dart';
import 'fake_member_terms.dart';
import 'fake_workspace_state.dart';

mixin FakeManagedIdentity on FakeWorkspaceState, FakeMemberTerms
    implements ManagedIdentityRepository {
  @override
  Future<String> createManagedMember(
    String workspaceId,
    PersonalInfo identity, {
    ManagedAccess access = ManagedAccess.unnarrowed,
    int share = 0,
    required String requestId,
  }) async {
    demoRequireFeature(this, WorkspaceFeature.managedProfiles,
        workspaceId: workspaceId, right: WorkspacePermission.manageMembers);
    if (access.narrowed) demoRequireFeature(this, WorkspaceFeature.managedProfileAccess, workspaceId: workspaceId);
    final content = (workspaceId, identity.normalized().toDb(), access.toJson(), share);
    if (_madeBy.answerTo(requestId, content) case final had?) return had;
    final id = 'managed-${nextManagedId++}';
    addManagedMember(id, workspaceId, identity, access: access);
    // a plan picked is asked for as any later change of plan
    if (share > 0) await requestMemberShare(id, share, requestId: requestId);
    return _madeBy.keep(requestId, content, id);
  }

  /// The people without an account, by the request that made each.
  final _madeBy = DemoAnsweredRequests<String>();

  /// Puts the customer [id] among the members under the fields of the billing record, [wire], named as the server names
  /// them; the courtesy, a free text there, is left out.
  void takeCustomerIn(String id, String workspaceId, Map<String, String> wire) {
    String of(String field) => wire[field] ?? '';
    addManagedMember(
      id,
      workspaceId,
      PersonalInfo(
        firstName: of('first_name'),
        lastName: of('last_name'),
        company: of('company'),
        street: of('street'),
        postalCode: of('postal_code'),
        city: of('city'),
        subdivision: of('subdivision'),
        countryCode: of('country_code'),
        phone: of('phone'),
        email: of('email'),
        vatId: of('vat_id'),
        legalId: of('legal_id'),
      ),
    );
  }

  /// Puts a person without an account among the members as [id]: a new one, or a customer who becomes a member.
  void addManagedMember(
    String id,
    String workspaceId,
    PersonalInfo identity, {
    ManagedAccess access = ManagedAccess.unnarrowed,
  }) {
    otherMembers.add(
      Member(
        id: id,
        workspaceId: workspaceId,
        userId: '',
        isAdmin: false,
        isOwner: false,
        status: MemberStatus.active,
        // #915 — the row carries the PUBLIC half only, as the server does.
        managedIdentity: PersonalInfo(
          courtesy: identity.courtesy,
          firstName: identity.firstName.trim(),
          lastName: identity.lastName.trim(),
          company: identity.company.trim(),
          countryCode: identity.countryCode.trim().toUpperCase(),
        ),
        managedName: identity.normalized().fullName,
        subscriptionPct: 0,
        managedAccess: access.toJson(),
      ),
    );
    managedIdentities[id] = identity.normalized();
  }

  /// What a joining compares of the profile kept for the record [id], by the server's names; empty where none is kept.
  Map<String, String> keptFields(String id) => switch (managedIdentities[id]) {
    null => const {},
    final kept => {
      'first_name': kept.firstName, 'last_name': kept.lastName, 'company': kept.company, 'street': kept.street,
      'postal_code': kept.postalCode, 'city': kept.city, 'country_code': kept.countryCode, 'email': kept.email,
      'phone': kept.phone, 'vat_id': kept.vatId, 'legal_id': kept.legalId,
    },
  };

  /// Writes the numbers a joining brings to, or takes from, the profile kept for the record [id]; null keeps the one there.
  void enterKeptNumbers(String id, {String? vatId, String? legalId}) =>
      managedIdentities[id] = (managedIdentities[id] ?? PersonalInfo.empty).copyWith(vatId: vatId, legalId: legalId);

  @override
  Future<PersonalInfo> managedIdentityOf(String memberId) async =>
      managedIdentities[memberId] ?? PersonalInfo.empty;
  @override
  Future<void> setManagedAccess(String memberId, ManagedAccess access) async {
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    // taking every name away always works
    if (access.narrowed) {
      final named = i >= 0 && ManagedAccess.fromJson(otherMembers[i].managedAccess).memberIds.contains(myMember.id);
      demoRequireFeature(this, WorkspaceFeature.managedProfileAccess,
          right: named ? null : WorkspacePermission.manageMembers);
    }
    lastManagedAccess = access;
    if (i >= 0) {
      otherMembers[i] = otherMembers[i].copyWith(
        managedAccess: access.toJson(),
      );
    }
  }

  @override
  Future<void> updateManagedIdentity(
    String memberId,
    PersonalInfo identity,
  ) async {
    final i = otherMembers.indexWhere((m) => m.id == memberId);
    if (i < 0) throw StateError('member not found');
    otherMembers[i] = otherMembers[i].copyWith(
      managedIdentity: identity.normalized(),
    );
    // #3674 — and the identity the member page reads back.
    managedIdentities[memberId] = identity.normalized();
  }

  @override
  Future<void> revokeHandover(String memberId) async {
    revokedHandovers.add(memberId);
    mintedInvitations.removeWhere((i) => i.memberId == memberId);
  }
}
