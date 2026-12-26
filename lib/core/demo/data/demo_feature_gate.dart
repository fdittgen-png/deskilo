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
/// business themselves. The right to edit sites is asked here, as the plan does not know the person either.
void Function(WorkspaceFeature feature) demoFunctionsGate(FakeWorkspaceState state) =>
    (feature) => demoRequireFeature(state, feature,
        right: feature == WorkspaceFeature.multiSite ? WorkspacePermission.manageSites : null);

/// The question whether deployments are on in the business a deployment writes.
void Function(String toWorkspaceId) demoDeploymentsGate(FakeWorkspaceState state) =>
    (to) => demoRequireFeature(state, WorkspaceFeature.deployments, workspaceId: to);

/// The question whether [feature] is on in the business that is open in [state], for a repository of the Demo that does
/// not know the business itself.
void Function() demoFeatureGate(FakeWorkspaceState state, WorkspaceFeature feature) =>
    () => demoRequireFeature(state, feature);
