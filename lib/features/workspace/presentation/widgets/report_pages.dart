// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3617 — the reports that are pages, declared once (the decision on
// #3617): each with its section, the address it opens, and the feature and
// right it needs. This one list feeds the desk's records table, the phone's
// tabs and the search's pages, so the three never disagree; a report whose
// feature is off or whose right the person lacks is in none of them, as it
// is not in the menu. Its name and what it covers are its own sentences.
import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_modules.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';

/// The section a report stands under: a tab on a phone, a chip at the desk.
enum ReportSection { overview, finance, analytics }

/// Which report a page is; its [name] is the page's id (the search keys on
/// it).
enum ReportPageKind { overview, register, status, vat, analysis }

/// One report that is a page.
@immutable
class ReportPage {
  const ReportPage({
    required this.kind,
    required this.section,
    required this.route,
    required this.icon,
  });

  final ReportPageKind kind;
  final ReportSection section;

  /// The page's id, as the search and the records table key it.
  String get id => kind.name;

  /// The address it opens.
  final String route;
  final IconData icon;

  /// Its name, as the menu and the search say it.
  String name(AppLocalizations l) => switch (kind) {
    ReportPageKind.register => l.invoiceRegisterTitle,
    ReportPageKind.status => l.statusTitle,
    ReportPageKind.vat => l.vatDeclTitle,
    ReportPageKind.overview => l.overviewTitle,
    ReportPageKind.analysis => l.biTitle,
  };

  /// What it covers: the report's own sentence.
  String covers(AppLocalizations l) => switch (kind) {
    ReportPageKind.register => l.reportCoversRegister,
    ReportPageKind.status => l.statusSubtitle,
    ReportPageKind.vat => l.reportCoversVat,
    ReportPageKind.overview => l.reportCoversOverview,
    ReportPageKind.analysis => l.reportCoversAnalysis,
  };
}

/// The reports [the person] may open, in menu order: their features on and
/// their rights held.
List<ReportPage> reportPagesFor({
  required Set<WorkspaceFeature> features,
  required Set<WorkspacePermission> permissions,
  bool isAdmin = false,
  bool actsAsOwner = false,
}) {
  bool on(WorkspaceFeature f) => features.contains(f);
  bool may(WorkspacePermission p) => permissions.contains(p);
  bool any(Set<WorkspacePermission> ps) => permissions.any(ps.contains);
  return [
    if (on(WorkspaceFeature.workspaceOverview))
      const ReportPage(
        kind: ReportPageKind.overview,
        section: ReportSection.overview,
        route: '/workspace-overview',
        icon: Icons.dashboard_outlined,
      ),
    if (on(WorkspaceFeature.invoicing) &&
        any({
          WorkspacePermission.viewFinances,
          WorkspacePermission.issueInvoices,
        }))
      const ReportPage(
        kind: ReportPageKind.register,
        section: ReportSection.finance,
        route: '/invoice-register',
        icon: Icons.table_rows_outlined,
      ),
    // #3627 — the status asks what its route and the server ask.
    if (on(WorkspaceFeature.workspaceStatus) &&
        any({WorkspacePermission.viewFinances}))
      const ReportPage(
        kind: ReportPageKind.status,
        section: ReportSection.finance,
        route: '/money/status',
        icon: Icons.account_balance_outlined,
      ),
    if (on(WorkspaceFeature.invoicing) &&
        on(WorkspaceFeature.vatDeclarations) &&
        // #4655 — the route's gate: the owner, or who reads the finances.
        (actsAsOwner || may(WorkspacePermission.viewFinances)))
      const ReportPage(
        kind: ReportPageKind.vat,
        section: ReportSection.finance,
        route: '/vat-declarations',
        icon: Icons.receipt_long_outlined,
      ),
    if (biAvailable(features: features, permissions: permissions))
      const ReportPage(
        kind: ReportPageKind.analysis,
        section: ReportSection.analytics,
        route: '/bi',
        icon: Icons.insights_outlined,
      ),
  ];
}
