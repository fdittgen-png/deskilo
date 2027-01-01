// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3603 (desk F2, second part) — the business on a desk, around the whole
// app rather than inside its routes. From the expanded window class a page
// whose route is shown on the desk (route_classes.dart) is drawn beside the
// navigation, under a top bar that names its place, in a window titled
// after it; the five tabs and every page opened over them alike. The desk is
// drawn around the router's own navigator: the pages, their back arrows,
// dialogs and sheets are exactly where they are without it, and a phone
// never meets it. Being above the navigator, the desk brings its own overlay
// (tooltips, menus) and the router (go, push); while a dialog or a sheet is
// open over the page, the navigation beside it rests under the same scrim.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/ui/kit/page_title.dart';
import '../../features/events/providers/event_providers.dart';
import '../../features/sessions/domain/studio_pages.dart' show studioPagesShown;
import '../../features/workspace/providers/workspace_providers.dart';
import '../route_classes.dart';
import '../route_ownership.dart' show RouteOwnership, currentRouteOf;
import 'chrome_role.dart';
import 'desk_breadcrumb.dart';
import 'desk_scaffold.dart';
import 'main_activity_lead.dart';
import 'shell_app_bar.dart';
import 'shell_destinations.dart';
import 'shell_drawer.dart';
import 'shell_menu.dart';
import 'shell_tabs.dart';

part 'desk_frame.g.dart';

/// Watches the router's navigator for a window opened over the page (a
/// dialog, a sheet, a menu page): the desk's navigation takes no input while
/// one is open, and lies under its scrim.
class DeskModalObserver extends NavigatorObserver {
  final List<PopupRoute<Object?>> _open = [];

  /// The scrim of the window on top; null while none is open.
  final ValueNotifier<Color?> scrim = ValueNotifier(null);

  void _changed() => scrim.value = _open.isEmpty
      ? null
      : (_open.last.barrierColor ?? Colors.transparent);

  @override
  void didPush(Route<Object?> route, Route<Object?>? previousRoute) {
    if (route is PopupRoute) {
      _open.add(route);
      _changed();
    }
  }

  @override
  void didPop(Route<Object?> route, Route<Object?>? previousRoute) =>
      _gone(route);

  @override
  void didRemove(Route<Object?> route, Route<Object?>? previousRoute) =>
      _gone(route);

  @override
  void didReplace({Route<Object?>? newRoute, Route<Object?>? oldRoute}) {
    if (oldRoute != null) _gone(oldRoute);
    if (newRoute is PopupRoute) didPush(newRoute, null);
  }

  void _gone(Route<Object?> route) {
    if (_open.remove(route)) _changed();
  }
}

/// The router navigator's window watch, one per app.
@Riverpod(keepAlive: true)
DeskModalObserver deskModalObserver(Ref ref) => DeskModalObserver();

/// The paths of each tab of the business, read from the router's own stateful
/// shell (the one place they are registered): index = the tab's [ShellBranch].
/// The new Me is a stateful shell as well and stands before it in the table, so
/// a shell of the person's own pages is passed over.
List<List<String>> _tabPaths(GoRouter router) {
  for (final route in router.configuration.routes) {
    if (route is! StatefulShellRoute) continue;
    final tabs = [
      for (final branch in route.branches)
        [
          for (final r in branch.routes)
            if (r is GoRoute) r.path,
        ],
    ];
    if (!isPersonalLayer(tabs.first.first)) return tabs;
  }
  return const [];
}

/// The tab [path] is, or -1 for a page outside the tabs.
int _branchOf(List<List<String>> tabs, String path) =>
    tabs.indexWhere((paths) => paths.contains(path));

/// Where a tab opens: the first path its branch registers.
String _branchLocation(List<List<String>> tabs, int branch) =>
    tabs[branch].first;

/// The shell's tabs as a page at [path] offers them, inside the shell or not:
/// what the menu is built from.
ShellTabs shellTabsAt(
  BuildContext context,
  WidgetRef ref,
  GoRouter router,
  String path,
) {
  final navs = shellNavFor(
    ref.watch(enabledFeaturesSyncProvider),
    ref.watch(myPermissionsProvider),
    lead: ref.watch(mainActivityLeadProvider),
  );
  final paths = _tabPaths(router);
  return (
    tabTitles: shellTabTitles(context, context.l10n),
    visibleBranches: [for (final n in navs) n.branch],
    navs: navs,
    currentIndex: _branchOf(paths, path),
    onBranch: (b) => router.go(_branchLocation(paths, b)),
  );
}

/// #3605 — where [path] sits in the business's navigation, as the desk's
/// breadcrumb, the window's title and the phone's bar name it, and the tabs as
/// the desk offers them: the entry of the menu that owns it, as the menu of
/// this window lists it. A tab with no entry here (the overview of a member
/// whose menu does not offer it) keeps its own name. [query] is the one of the
/// page at [path]; null reads it from the page shown now. Needs the router
/// above [context] (InheritedGoRouter).
({List<DeskCrumb> crumbs, ShellTabs tabs}) deskPlaceOf(
  BuildContext context,
  WidgetRef ref,
  GoRouter router,
  String path, {
  Map<String, String>? query,
}) {
  final tabs = shellTabsAt(context, ref, router, path);
  final tabTitles = tabs.tabTitles;
  final branch = tabs.currentIndex;
  // #4821 — named by the route-ownership map, for the route shown now.
  final crumbs = ShellMenu.of(
    context,
    ref,
    permanent: deskShownAt(context, path, inBusiness: true),
    tabs: tabs,
  ).ownerOf(path, query: query ?? _queryAt(router, path)).crumbs;
  // #4060 — a conversation is a page outside the tabs whose place is
  // Messages, even where that entry is folded into the calendar hub: its
  // crumb says so, and the person's name follows it.
  final tabTitle =
      shellBranchPageName(
        path,
        context.l10n,
        studio: studioPagesShown(ref.watch(enabledFeaturesSyncProvider), ref.watch(myPermissionsProvider)),
      ) ??
      (branch >= 0
          ? tabTitles[branch]
          : placeOf(path) == 'drawer-tab-${ShellBranch.messages}'
          ? tabTitles[ShellBranch.messages]
          : null);
  return (
    crumbs: crumbs.isEmpty && tabTitle != null
        ? <DeskCrumb>[(label: tabTitle, entry: null)]
        : crumbs,
    tabs: tabs,
  );
}

/// #4836 — the query of the page shown at [path]: a view a menu entry opens
/// by its query is that entry's (the week planner).
Map<String, String> _queryAt(GoRouter router, String path) {
  final uri = currentRouteOf(router);
  return uri.path == path ? uri.queryParameters : const {};
}

/// The desk around [child], the router's navigator, for the page at [path].
class DeskFrame extends StatelessWidget {
  const DeskFrame({
    required this.router,
    required this.path,
    required this.child,
    super.key,
  });

  final GoRouter router;
  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context) => InheritedGoRouter(
    goRouter: router,
    child: Overlay.wrap(
      child: _Desk(path: path, child: child),
    ),
  );
}

class _Desk extends ConsumerWidget {
  const _Desk({required this.path, required this.child});

  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = GoRouter.of(context);
    final (:crumbs, :tabs) = deskPlaceOf(context, ref, router, path);
    // #3789 — a sub-page's own name follows its place.
    final shown = withPageName(crumbs, PageNameScope.nameOf(context));
    // #4019 — where the role decides the page, the breadcrumb names it.
    final role = chromeRoleFor(context, ref, path);
    final pendingEvents = ref.watch(myPendingEventCountProvider).value ?? 0;
    return ValueListenableBuilder(
      valueListenable: ref.watch(deskModalObserverProvider).scrim,
      builder: (context, scrim, _) => DeskScaffold(
        navigation: ({required rail}) => ShellDrawer.of(
          tabs,
          pendingEvents: pendingEvents,
          permanent: true,
          rail: rail,
        ),
        title: ({required wraps}) =>
            DeskBreadcrumb(
              crumbs: shown,
              router: router,
              wraps: wraps,
              role: role,
            ),
        titleWidth: crumbsWidth(context, shown),
        controls: shellBarControls(context, ref, currentIndex: tabs.currentIndex),
        path: path,
        scrim: scrim,
        // #3789 — the selected entry's name, so a page's own bar does not
        // say it a second time (PageTitle).
        body: DeskPlaceLabel(label: shown.lastOrNull?.label, child: child),
      ),
    );
  }
}
