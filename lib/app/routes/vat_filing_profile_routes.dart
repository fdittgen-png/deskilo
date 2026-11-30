// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4533 -- the VAT filing profiles' route list (Master data): who files the VAT returns, dated per country. One GoRoute and its RouteAccess;
// router.dart composes the list.
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/money/presentation/screens/vat_filing_profiles_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../route_access.dart';
import '../route_env.dart';

/// Routes of the vatFilingProfiles feature.
List<RouteBase> vatFilingProfileRoutes(RouteEnv env) => [
  GoRoute(
    path: Routes.moneyVatFilingProfiles,
    redirect: env.guard(const RouteAccess(features: [WorkspaceFeature.vatFilingProfiles], to: '/money')),
    builder: (context, state) => const VatFilingProfilesScreen(),
  ),
];
