// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3603 — the business's navigation for one person, assembled once: the
// drawer and the desk's sidebar and rail render it, and the desk's top bar
// and window title name the place a route declares from the same entries.
// It was the first half of ShellDrawer.build; the entries are unchanged.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/money/domain/bank/bank_records.dart' show bankStatementReaders;
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart'
    show showsMemberAccountMenu;
import '../../features/workspace/presentation/widgets/setup_resume_banner.dart'
    show setupGuideOpenFor;
import '../../features/workspace/presentation/widgets/workspace_reports.dart';
import '../../features/workspace/providers/site_figures_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../route_classes.dart' show placeOf;
import '../route_ownership.dart' show currentRouteOf;
import 'main_activity_lead.dart';
import 'shell_destinations.dart';
import 'shell_drawer_entries.dart';
import 'shell_nav_groups.dart';

/// The shell's tabs as the navigation offers them: their titles, the ones
/// shown, the destination table (#3551), the open one (-1 outside the tabs)
/// and how one is opened.
typedef ShellTabs = ({
  List<String> tabTitles,
  List<int> visibleBranches,
  List<ShellNav>? navs,
  int currentIndex,
  ValueChanged<int> onBranch,
});

/// One part of the desk's breadcrumb: a label, and the entry it opens.
typedef DeskCrumb = ({String label, DrawerEntry? entry});

/// #3789 — [crumbs] followed by the page's own [name] ("Settings ›
/// Colours"): only when the page has one and it is not the place's own
/// name already. An empty [name] is one still read: its crumb is a grey line.
List<DeskCrumb> withPageName(List<DeskCrumb> crumbs, String? name) =>
    name == null || crumbs.isEmpty || crumbs.last.label == name
    ? crumbs
    : [...crumbs, (label: name, entry: null)];

/// The entries of the navigation, in the groups the drawer shows them in.
class ShellMenu {
  ShellMenu._({
    required this.navigation,
    required this.administration,
    required this.reporting,
    required this.account,
    required this.groups,
  });

  /// Reads what decides the entries and assembles them. [permanent]: shown
  /// beside the page (a tap does not close a drawer first).
  factory ShellMenu.of(
    BuildContext context,
    WidgetRef ref, {
    required bool permanent,
    required ShellTabs tabs,
    VoidCallback? openToPay,
  }) {
    final (:tabTitles, :visibleBranches, :navs, :currentIndex, :onBranch) =
        tabs;
    // #4821 — the page shown now, after every redirect and pop.
    final uri = currentRouteOf(GoRouter.of(context));
    final path = uri.path;
    final features = ref.watch(enabledFeaturesSyncProvider);
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final perms = ref.watch(myPermissionsProvider);
    /// Opens [route] from a line of the menu: over the tabs, or in their
    /// place without [push].
    void go(String route, {bool push = true}) {
      leaveDrawer(context, permanent: permanent);
      // #4821 — beside the page the menu is always there: what it opens is a
      // navigation root, in place of the page before, with no back arrow. A
      // phone's drawer belongs to the tabs: its page is pushed over them.
      if (push && !permanent) {
        // The page a quick first tap has just opened is not opened again.
        final shown = currentRouteOf(GoRouter.of(context));
        if (shown != Uri.parse(route)) unawaited(context.push(route));
      } else {
        context.go(route);
      }
    }

    final entries = DrawerEntries(
      context: context,
      features: features,
      permissions: perms,
      // #1598 — the effective permission set, watched, decides the account
      // entry's name in the drawer exactly as it does in the app bar.
      accountMenu: showsMemberAccountMenu(
        features: features,
        permissions: perms,
      ),
      permanent: permanent,
      visibleBranches: visibleBranches,
      navs: navs,
      path: path,
      tabTitles: tabTitles,
      currentIndex: currentIndex,
      onBranch: onBranch,
      go: go,
      actsAsOwner: ref.watch(myMemberProvider).value?.actsAsOwner ?? false,
      setupOpen: setupGuideOpenFor(ref, workspace?.id),
      openToPay: openToPay,
      // #3926 — for the owner and who may read them; #5136 — a page of its own
      openBankStatements:
          workspace != null &&
              features.contains(WorkspaceFeature.bankImport) &&
              ((ref.watch(myMemberProvider).value?.isOwner ?? false) ||
                  perms.any((p) => bankStatementReaders.contains(p.wireName)))
          ? () => go(Routes.moneyBank)
          : null,
    );
    final administration = [
      ...entries.setupGuide(),
      ...entries.administration(),
    ];
    final member = ref.watch(myMemberProvider).value;
    final sections = reportingSections(
      features: features,
      permissions: perms,
      isAdmin: member?.isAdmin ?? false,
      actsAsOwner: member?.actsAsOwner ?? false,
    );
    final section = uri.queryParameters['section'];
    bool onSection(String id) =>
        path == '/reports' &&
        (section ?? sections.where((s) => s != 'analytics').firstOrNull) == id;
    final reporting = entries.reporting(
      sections: sections,
      onSection: onSection,
      comparesSites: ref.watch(siteFiguresShownProvider),
    );
    final navigation = entries.navigation(
      lead: ref.watch(mainActivityLeadProvider),
    );
    return ShellMenu._(
      navigation: navigation,
      administration: administration,
      reporting: reporting,
      account: entries.account(),
      groups: navGroupsOf(
        entries,
        administration: administration,
        reporting: reporting,
      ),
    );
  }

  final List<DrawerEntry> navigation;
  final List<DrawerEntry> administration;
  final List<DrawerEntry> reporting;
  final List<DrawerEntry> account;
  final List<NavGroup> groups;

  /// Where [path] sits, as the sidebar shows it: the group, its second level
  /// where it has them, and the current entry ("Sales & collections › Setup ›
  /// Payment methods"; "Purchases › Suppliers" for a group that lists its
  /// entries directly), the entry alone for a destination outside any group,
  /// the group alone for a route placed on a group with no entry current.
  /// Empty when the place is not offered to this person (its feature is
  /// off): nothing is named, nothing selected. An entry's crumb opens its
  /// page, the way back from a page opened on it.
  ///
  /// #4836 — an entry that opens a view of a page by its [query] (the week
  /// planner: `/calendar?board=sessions`) owns that view, not the page's own
  /// place: an entry leads to itself.
  List<DeskCrumb> crumbsOf(
    String path, {
    Map<String, String> query = const {},
  }) {
    final view = [
      ...navigation,
      ...account,
      for (final g in groups) ...g.everyEntry,
    ].where((e) => _opensView(e, path, query)).firstOrNull;
    bool current(DrawerEntry e) =>
        view == null ? entryIsCurrent(e, path) : e.key == view.key;
    final place = placeOf(path);
    List<DeskCrumb>? inGroup(NavGroup g) {
      for (final s in g.sub) {
        final found = inGroup(s);
        if (found != null) return [(label: g.title, entry: null), ...found];
      }
      for (final e in g.entries) {
        if (current(e)) {
          // #4066 — a group and its entry of the same name are one level:
          // named once ("Accounting & VAT › Exports").
          return [
            if (g.title != e.label) (label: g.title, entry: null),
            (label: e.label, entry: e),
          ];
        }
      }
      return g.id == place && !g.isEmpty
          ? [(label: g.title, entry: null)]
          : null;
    }

    // #4836 — a group is the whole map of its pages: a main activity is
    // named in its group ("Sales & collections › Till"), as the rail's
    // flyout and the open group show it.
    for (final g in groups) {
      final found = inGroup(g);
      if (found != null) return found;
    }
    for (final e in [...navigation, ...account]) {
      if (current(e)) return [(label: e.label, entry: e)];
    }
    return const [];
  }
}

/// Whether [e] opens a view of [path] by a query that [query] carries: its
/// route names the same path and each of its parameters with the same value.
bool _opensView(DrawerEntry e, String path, Map<String, String> query) {
  final route = e.route;
  if (route == null || !route.contains('?')) return false;
  final uri = Uri.parse(route);
  return uri.path == path &&
      uri.queryParameters.entries.every((p) => query[p.key] == p.value);
}
