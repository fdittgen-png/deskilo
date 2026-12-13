// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — what the router's route lists and redirect read: the providers
// behind one small object, so a route list takes an environment instead of
// the router's closure over `ref`.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/navigation/routes.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';
import 'route_access.dart';
import 'shell/desk_scaffold.dart' show deskShownAt;

/// #4844 -- whether the person may open Money now: its tab enabled and one
/// of the permissions `/money` asks held. What a screen outside Money asks
/// before it sends someone there, so it never sends them to a refusal.
final moneyOpensProvider = Provider.autoDispose<bool>((ref) =>
    ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.moneyTab) &&
    mayOpen(Routes.money, ref.watch(myPermissionsProvider)));

/// The router's view of the app: an [AccessContext] over providers, read
/// at the moment a redirect asks (nothing is cached, nothing is written).
class RouteEnv implements AccessContext {
  RouteEnv(this.ref);

  final Ref ref;

  /// A rebuilt router may be asked once more; it answers "stay".
  bool get mounted => ref.mounted;

  @override
  bool featureEnabled(WorkspaceFeature feature) =>
      !ref.mounted || enabledFeatures.contains(feature);

  @override
  Set<WorkspaceFeature> get enabledFeatures =>
      ref.read(enabledFeaturesSyncProvider);

  @override
  Set<WorkspacePermission> get permissions => ref.read(myPermissionsProvider);

  @override
  bool get actsAsOwner =>
      ref.read(myMemberProvider).value?.actsAsOwner ?? false;

  @override
  bool get canAdminister =>
      ref.read(myMemberProvider).value?.canAdminister ?? false;

  @override
  bool get isAdmin => ref.read(myMemberProvider).value?.isAdmin ?? false;

  @override
  bool get hasPairedTwin =>
      ref.read(currentWorkspaceProvider).value?.pairId.isNotEmpty ?? false;

  /// #1085 — the redirect of a route declared with [access]. The door asks
  /// EXACTLY what the entry point's tile asks: `myPermissions` is the one
  /// client-side gate, and a route that reads a role flag instead drifts
  /// from its own menu entry the moment an owner delegates.
  GoRouterRedirect guard(RouteAccess access) =>
      (context, state) => !ref.mounted ? null : access.redirectFor(this);

  /// #3926 — `/money/cash`: refused without the money tab; at the desk,
  /// where its doors are the Cash group's entries, the first one the person
  /// may open ([cashDeskLanding]). A phone keeps the page.
  String? cashRedirect(BuildContext context, GoRouterState state) {
    if (!ref.mounted) return null;
    final refused = const RouteAccess(
      features: [WorkspaceFeature.moneyTab],
      to: '/money',
    ).redirectFor(this);
    if (refused != null) return refused;
    return deskShownAt(context, '/money/cash', inBusiness: true)
        ? cashDeskLanding(this)
        : null;
  }
}
