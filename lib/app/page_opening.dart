// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a page a refusal sends the person to opens for them: asked before
// the button is shown, so that nobody is sent to a page that turns them away.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/navigation/routes.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/presentation/screens/features_screen.dart';
import '../features/workspace/providers/workspace_providers.dart';
import 'route_access.dart' show mayOpen;

/// Where the function that keeps the books is switched on.
final String booksSwitchPage = FeaturesScreen.locationOf(WorkspaceFeature.accountingBook);

/// Where the function that keeps the log of the exports is switched on.
final String exportLogSwitchPage = FeaturesScreen.locationOf(WorkspaceFeature.accountingPeriods);

/// The functions each page belongs to: it is closed while one is off.
const _functions = <String, Set<WorkspaceFeature>>{
  Routes.bookChart: {WorkspaceFeature.moneyTab, WorkspaceFeature.accountingBook},
  Routes.legalIdentity: {WorkspaceFeature.invoicing},
  Routes.paymentMethods: {WorkspaceFeature.moneyTab},
  Routes.moneyPurchases: {WorkspaceFeature.purchases},
  Routes.moneyCustomers: {WorkspaceFeature.billingCustomers},
  Routes.billing: {WorkspaceFeature.moneyTab},
  Routes.documents: {WorkspaceFeature.documents},
  '/report-editor': {WorkspaceFeature.reportDesigner},
};

/// Whether the function that keeps the books is switched off.
bool booksSwitchedOff(BuildContext context) => !ProviderScope.containerOf(
  context,
  listen: false,
).read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.accountingBook);

/// Whether the page at [location] opens for the person of [context] now: its
/// functions on, one of its rights held; the suppliers with either function that has them, the legal identity for an
/// owner only.
bool pageOpens(BuildContext context, String location) {
  final container = ProviderScope.containerOf(context, listen: false);
  final path = Uri.parse(location).path;
  final features = container.read(enabledFeaturesSyncProvider);
  return features.containsAll(_functions[path] ?? const {}) &&
      (path != Routes.moneySuppliers || suppliersOpenWith(features)) &&
      mayOpen(path, container.read(myPermissionsProvider)) &&
      (path != Routes.legalIdentity || (container.read(myMemberProvider).value?.actsAsOwner ?? false));
}
