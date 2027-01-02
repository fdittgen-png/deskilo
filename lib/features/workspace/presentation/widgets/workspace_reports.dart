// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/feature_sheets.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_tab_bar.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_modules.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/workspace_providers.dart';
import 'report_pages.dart';
import 'reports_table.dart';

/// Whether the way to the designer of the printed documents is offered: to who
/// may save a design. Managing the links of the document library does not open
/// it, since the server would refuse that person's Save.
bool _designsOffered(Set<WorkspaceFeature> features, Set<WorkspacePermission> permissions) =>
    features.contains(WorkspaceFeature.invoicePdfTemplate) &&
    permissions.contains(WorkspacePermission.designDocuments);

/// Existing destinations keep their own feature and permission checks.
bool workspaceReportsAvailable(Set<WorkspaceFeature> features,
    Set<WorkspacePermission> permissions, {bool isAdmin = false}) =>
    permissions.contains(WorkspacePermission.workspaceSettings) ||
    (features.contains(WorkspaceFeature.invoicing) &&
      permissions.any({WorkspacePermission.viewFinances, WorkspacePermission.issueInvoices}.contains)) ||
    (isAdmin && features.contains(WorkspaceFeature.workspaceStatus) &&
      permissions.any({WorkspacePermission.viewMyMoney, WorkspacePermission.viewFinances, WorkspacePermission.issueInvoices, WorkspacePermission.manageBilling}.contains)) ||
    biAvailable(features: features, permissions: permissions) ||
    _designsOffered(features, permissions);

/// #2313 — the sections of the Reporting area this reader may open, in menu
/// order: `finance`, `documents`, `analytics`, `templates`. The drawer's
/// Reporting group and the Reports page's tabs both come from here, so a
/// sub-item is never offered for a tab the page would not show.
List<String> reportingSections({
  required Set<WorkspaceFeature> features,
  required Set<WorkspacePermission> permissions,
  bool isAdmin = false,
  bool actsAsOwner = false,
}) {
  // #3617 — the sections of the report pages come from their one list.
  final pages = reportPagesFor(
    features: features,
    permissions: permissions,
    isAdmin: isAdmin,
    actsAsOwner: actsAsOwner,
  );
  bool has(ReportSection s) => pages.any((p) => p.section == s);
  return [
    if (has(ReportSection.finance)) 'finance',
    if (permissions.contains(WorkspacePermission.workspaceSettings)) 'documents',
    if (has(ReportSection.analytics)) 'analytics',
    if (_designsOffered(features, permissions)) 'templates',
  ];
}

/// What the Reports page is called while it shows [section]: as the menu calls the entry that opens it, and by its own
/// name for a section without one.
String reportsPageTitle(AppLocalizations l, String? section) =>
    {'finance': l.uxReportsFinance, 'documents': l.uxReportsWorkspace, 'templates': l.uxReportsTemplates}[section] ??
    l.uxReportsTitle;

class WorkspaceReports extends ConsumerWidget {
  const WorkspaceReports({required this.workspaceName, required this.documents, this.initialSection, super.key});
  final String workspaceName;
  final List<Widget> documents;

  /// #2313 — the tab the Reporting menu asked for (`/reports?section=`).
  final String? initialSection;
  /// At the desk: the section the menu opened, or every report with the tools under it without one.
  Widget _deskSection({required List<ReportPage> pages, required List<Widget> tools, required List<Widget> templates}) {
    final section = ReportSection.values.where((s) => s.name == initialSection).firstOrNull;
    final tiles = switch (initialSection) {
      'documents' => documents,
      'templates' => templates,
      _ => const <Widget>[],
    };
    if (tiles.isNotEmpty) {
      return ListView(key: ValueKey('reports-section-$initialSection'), padding: AppSpacing.gutterAll, children: tiles);
    }
    final shown = [for (final p in pages) if (section == null || p.section == section) p];
    return shown.isEmpty || section == null
        ? ReportsTable(pages: pages, tools: tools)
        : ReportsTable(key: ValueKey('reports-section-$initialSection'), pages: shown, tools: const []);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final features = ref.watch(enabledFeaturesSyncProvider);
    final permissions = ref.watch(myPermissionsProvider);
    final member = ref.watch(myMemberProvider).value;
    final pages = reportPagesFor(
      features: features,
      permissions: permissions,
      isAdmin: member?.isAdmin ?? false,
      actsAsOwner: member?.actsAsOwner ?? false,
    );
    final templates = _designsOffered(features, permissions);
    final templateTile = ListTile(key: const ValueKey('reports-templates'), leading: const Icon(Icons.edit_note_outlined),
      title: Text(features.contains(WorkspaceFeature.reportDesigner) ? l.reportEditorTitle : l.invoiceTemplateTitle),
      subtitle: Text(l.invoiceTemplateHint), trailing: const Icon(Icons.chevron_right),
      onTap: () => openFeatureSheet(context, ref, FeatureSheet.invoiceTemplate));
    final tools = [...documents, if (templates) templateTile];
    // #3617 — at the desk the reports are one records table.
    if (WindowClass.of(context).index >= WindowClass.expanded.index) {
      return _deskSection(pages: pages, tools: tools, templates: [if (templates) templateTile]);
    }
    Widget link(ReportPage p) => ListTile(key: ValueKey('reports-${p.id}'), leading: Icon(p.icon),
      title: Text(p.name(l)), subtitle: Text(p.covers(l)), trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push(p.route));
    List<Widget> of(ReportSection s) => [for (final p in pages) if (p.section == s) link(p)];
    final sections = <(String, String, List<Widget>)>[
      // #2583 — the overview: what needs the person, then the figures.
      if (of(ReportSection.overview).isNotEmpty) ('overview', l.overviewTitle, of(ReportSection.overview)),
      if (of(ReportSection.finance).isNotEmpty) ('finance', reportsPageTitle(l, 'finance'), of(ReportSection.finance)),
      if (documents.isNotEmpty) ('documents', reportsPageTitle(l, 'documents'), documents),
      if (of(ReportSection.analytics).isNotEmpty) ('analytics', l.biTitle, of(ReportSection.analytics)),
      if (templates) ('templates', reportsPageTitle(l, 'templates'), [templateTile]),
    ];
    final initial = sections.indexWhere((s) => s.$1 == initialSection);
    return DefaultTabController(length: sections.length, initialIndex: initial < 0 ? 0 : initial,
      child: _SectionInAddress(sections: [for (final section in sections) section.$1], child: Column(children: [
      ListTile(title: Text(workspaceName), subtitle: Text(l.uxReportsHint)),
      AppTabBar(tabs: [
        for (final section in sections) AppTab(section.$2, key: ValueKey('workspace-section-${section.$1}')),
      ]),
      Expanded(child: TabBarView(children: [
        for (final section in sections) ListView(padding: AppSpacing.gutterAll,
          children: section.$3),
      ])),
    ])));
  }
}

/// Keeps the page's address on the tab shown, so that its title, the menu and a reload follow the reader from one
/// section to the next. Without a router nothing is written.
class _SectionInAddress extends StatefulWidget {
  const _SectionInAddress({required this.sections, required this.child});

  /// The ids of the tabs, in their order.
  final List<String> sections;
  final Widget child;

  @override
  State<_SectionInAddress> createState() => _SectionInAddressState();
}

class _SectionInAddressState extends State<_SectionInAddress> {
  TabController? _tabs;
  int _shown = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabs = DefaultTabController.of(context);
    if (tabs == _tabs) return;
    _tabs?.removeListener(_follow);
    _tabs = tabs..addListener(_follow);
    _shown = tabs.index;
  }

  @override
  void dispose() {
    _tabs?.removeListener(_follow);
    super.dispose();
  }

  void _follow() {
    final index = _tabs!.index;
    if (index == _shown) return;
    _shown = index;
    if (GoRouter.maybeOf(context) == null) return;
    context.replace(Uri(path: Routes.reports, queryParameters: {'section': widget.sections[index]}).toString());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
