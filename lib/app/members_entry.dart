// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page the menu's entry for the members opens: a right that opens one of these pages has its way there.
import '../core/navigation/routes.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../l10n/app_localizations.dart';
import 'route_access.dart';

/// The first page about the members that [held] opens while its function is on in [features], with its title: the list of
/// members, the personal data desk, the disposal of client records. Null when none is open to the person.
({String route, String title})? membersEntry(
  AppLocalizations l10n,
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> held,
) {
  final pages = [
    (route: Routes.members, title: l10n.membersTitle),
    if (features.contains(WorkspaceFeature.memberDataExport)) (route: Routes.membersPrivacy, title: l10n.privacyAdminTitle),
    if (features.contains(WorkspaceFeature.clientRecords))
      (route: Routes.membersRecordDisposal, title: l10n.recordDisposalTitle),
  ];
  return pages.where((page) => mayOpen(page.route, held)).firstOrNull;
}
