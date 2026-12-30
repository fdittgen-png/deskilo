// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import 'demo_workspace_domain.dart';
import 'fake_workspace_state.dart';

/// Refuses as the server does while [feature] is switched off in the business [workspaceId] (the open one when null), with
/// its code and the function in the detail.
///
/// Where the server asks a right first, that is [right], or [ownerOnly]: whoever acts without it is told so and learns
/// nothing about the function. While the function is on nothing is asked here: the Demo offers these acts only to whoever
/// may do them.
void demoRequireFeature(
  FakeWorkspaceState state,
  WorkspaceFeature feature, {
  String? workspaceId,
  WorkspacePermission? right,
  bool ownerOnly = false,
}) {
  final refusal = demoFeatureRefusal(state, feature, workspaceId: workspaceId, right: right, ownerOnly: ownerOnly);
  if (refusal != null) throw refusal;
}

/// Refuses as the server does when the signed-in person of [state] does not hold [right].
void demoRequireRight(FakeWorkspaceState state, WorkspacePermission right) {
  if (state.heldRights?.call().contains(right) ?? true) return;
  throw const PostgrestException(message: 'you may not do this', code: DkCode.dkn01);
}

/// What [demoRequireFeature] throws, as a value, or null while [feature] is on: for the bookings of the Demo, whose
/// refusals have a shape of their own.
PostgrestException? demoFeatureRefusal(
  FakeWorkspaceState state,
  WorkspaceFeature feature, {
  String? workspaceId,
  WorkspacePermission? right,
  bool ownerOnly = false,
}) {
  final me = state.myMember;
  final space = state.target(workspaceId ?? me.workspaceId);
  if (space == null || effectiveFeatures(resolveEnabledFeatures(space.featureFlags)).contains(feature)) return null;
  final may = (!ownerOnly || me.isOwner) && (right == null || effectivePermissions(me, space).contains(right));
  if (!may) return const PostgrestException(message: 'you may not do this', code: DkCode.dkn01);
  return PostgrestException(
    message: 'this function is off in this business',
    code: DkCode.dkg01,
    details: jsonEncode({'feature': feature.dbKey}),
  );
}

/// The question whether a function is on in the business of [state], for its plan and its requests, which do not know the
/// business themselves. The right to edit sites and to change the terms of a member is asked here, as they do not know the
/// person either.
void Function(WorkspaceFeature feature) demoFunctionsGate(FakeWorkspaceState state) =>
    (feature) => demoRequireFeature(state, feature,
        right: switch (feature) {
          WorkspaceFeature.multiSite => WorkspacePermission.manageSites,
          WorkspaceFeature.memberPaymentTerms => WorkspacePermission.paymentTermsEdit,
          _ => null,
        });

/// The functions of a business as its money and its customers ask for them in the Demo; those know neither the business
/// nor the person.
class DemoMoneyFunctions {
  /// Answers for the businesses of [_state].
  const DemoMoneyFunctions(this._state);

  final FakeWorkspaceState _state;

  /// Whether [feature] is on in [workspaceId].
  bool isOn(WorkspaceFeature feature, String workspaceId) =>
      demoFeatureRefusal(_state, feature, workspaceId: workspaceId) == null;

  /// The rights that read and give the answers about a payment a provider gave back.
  static const _paymentRights = [WorkspacePermission.viewFinances, WorkspacePermission.issueInvoices];

  /// Whether the person of the Demo answers for the payments of [workspaceId].
  bool answersForPayments(String workspaceId) {
    final space = _state.target(workspaceId);
    return space != null && effectivePermissions(_state.myMember, space).any(_paymentRights.contains);
  }

  /// The record of the person of the Demo in the business that is open.
  String get myMemberId => _state.myMember.id;

  /// Refuses whoever does not answer for the payments of [workspaceId].
  void requirePayments(String workspaceId) =>
      require(WorkspaceFeature.moneyTab, workspaceId, oneOf: _paymentRights);

  /// Refuses while [feature] is off in [workspaceId]; whoever holds none of [oneOf] hears that first.
  void require(
    WorkspaceFeature feature,
    String workspaceId, {
    List<WorkspacePermission> oneOf = const [],
    bool ownerOnly = false,
  }) {
    final space = _state.target(workspaceId);
    final held = space == null ? const <WorkspacePermission>{} : effectivePermissions(_state.myMember, space);
    demoRequireFeature(_state, feature,
        workspaceId: workspaceId,
        right: oneOf.where(held.contains).firstOrNull ?? oneOf.firstOrNull,
        // an active co-owner stands beside the owner
        ownerOnly: ownerOnly && !_state.myMember.actsAsOwner);
  }

  /// Refuses a consumption while the services are off: one's own takes no right, somebody else's does.
  void requireConsumption(String workspaceId, String subjectMemberId) => require(WorkspaceFeature.services, workspaceId,
      oneOf: [if (subjectMemberId != _state.myMember.id) WorkspacePermission.manageServices]);
}

/// The question whether deployments are on in the business a deployment writes.
void Function(String toWorkspaceId) demoDeploymentsGate(FakeWorkspaceState state) =>
    (to) => demoRequireFeature(state, WorkspaceFeature.deployments, workspaceId: to);

/// The question whether [feature] is on in the business that is open in [state], for a repository of the Demo that does
/// not know the business itself.
void Function() demoFeatureGate(FakeWorkspaceState state, WorkspaceFeature feature) =>
    () => demoRequireFeature(state, feature);

/// Whether the business [workspaceId] of [workspaces] has the milestones of its projects.
bool demoMilestonesOn(FakeWorkspaceState workspaces, String workspaceId) =>
    demoFeatureRefusal(workspaces, WorkspaceFeature.projectMilestones, workspaceId: workspaceId) == null;
