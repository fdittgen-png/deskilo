// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4534 -- the privacy records' route list (Master data): the retention policies and the data stores a business keeps on record. Two
// GoRoutes and their RouteAccess; router.dart composes the list.
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/presentation/screens/privacy_records_screen.dart';
import '../route_access.dart';
import '../route_env.dart';

/// Routes of the privacyRecords feature.
List<RouteBase> privacyRecordRoutes(RouteEnv env) => [
  GoRoute(
    path: Routes.settingsRetentionPolicies,
    redirect: env.guard(const RouteAccess(features: [WorkspaceFeature.privacyRecords], to: Routes.settingsMasterData)),
    builder: (context, state) => const PrivacyRecordsScreen(kind: PrivacyRecordKind.policies),
  ),
  GoRoute(
    path: Routes.settingsDataStores,
    redirect: env.guard(const RouteAccess(features: [WorkspaceFeature.privacyRecords], to: Routes.settingsMasterData)),
    builder: (context, state) => const PrivacyRecordsScreen(kind: PrivacyRecordKind.stores),
  ),
];
