// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page says while its function is switched off: the same words as the
// notice of a page that closed, and the switch for whoever may use it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/features/function_off_notice.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/workspace_providers.dart';
import '../../providers/workspace_roles_providers.dart';
import '../feature_names.dart';
import '../screens/features_screen.dart';

/// That [feature] is switched off in the [business] (null while it is not read) and, with [askOwner], who can switch it
/// on.
String functionOffText(
  AppLocalizations l10n,
  WorkspaceFeature feature, {
  required String? business,
  required bool askOwner,
}) {
  final name = featureName(l10n, feature);
  return switch (business) {
    null when askOwner => l10n.closedPageFunctionOffAskOwner(name),
    null => l10n.closedPageFunctionOff(name),
    _ when askOwner => l10n.closedPageFunctionOffInAskOwner(name, business),
    _ => l10n.closedPageFunctionOffIn(name, business),
  };
}

/// Whether the person's rights are known: until then nobody holds any, and an owner would be told to ask the owner.
bool rightsRead({required bool memberRead, required bool rolesLoading}) => memberRead && !rolesLoading;

/// The line at the top of a page that stays readable while [feature] is switched off.
class SwitchedOffNotice extends ConsumerWidget {
  const SwitchedOffNotice({super.key, required this.feature});

  /// The function that is off.
  final WorkspaceFeature feature;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final business = ref.watch(currentWorkspaceProvider).settled?.name.trim() ?? '';
    final maySwitchOn = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageConfiguration);
    final known = rightsRead(
      memberRead: ref.watch(myMemberProvider).settled != null,
      rolesLoading: ref.watch(workspaceRoleAssignmentsProvider).isLoading,
    );
    return InlineBanner(
      icon: Icons.toggle_off_outlined,
      severity: InlineBannerSeverity.info,
      text: functionOffText(
        l10n,
        feature,
        business: business.isEmpty ? null : business,
        askOwner: !maySwitchOn && known,
      ),
      actionLabel: maySwitchOn ? l10n.closedPageSwitchOn : null,
      onAction: maySwitchOn ? () => context.push(FeaturesScreen.locationOf(feature)) : null,
      actionKey: const ValueKey('switched-off-switch-on'),
    );
  }
}

/// The words of a function that is off, for the features that know it by its key only.
final functionOffNoticeFromWorkspace = functionOffNoticeProvider.overrideWithValue(
  (key) => SwitchedOffNotice(feature: WorkspaceFeature.values.firstWhere((f) => f.dbKey == key)),
);
