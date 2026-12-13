// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4821 — THE route-ownership map: for the route the app is on, who owns it in
// the business's navigation. One answer read by the desk's breadcrumb
// (desk_frame.dart), the window's title (window_title.dart), the highlighted
// entry (shell_drawer_tiles.dart, desk_rail.dart: `entryIsCurrent`) and the
// menu's way of opening a page (shell_menu.dart): a navigation root is opened
// in place of the page before, so it has no back arrow; the same page reached
// from a task or a link keeps its way back.
//
// Its columns live where they are declared once:
// - the place (the entry or group that owns the route): `RouteRule.place`
//   in route_classes.dart, checked against the navigation by
//   test/lint/desk_places_test.dart and for every router path by
//   test/lint/route_ownership_test.dart;
// - the breadcrumb and the title: the place's group and entry
//   (`ShellMenu.crumbsOf`), followed by the page's own name when the page on
//   top gives one (`PageNameScope`);
// - the root: a route a menu entry opens itself.
//
// Every one of them is read for the CURRENT route ([currentRouteOf]): what the
// router shows now, never an address it was asked for and then redirected
// from (`/events` → `/calendar?view=alerts`) or a page that was popped.
import 'package:go_router/go_router.dart';

import 'shell/shell_drawer_entries.dart';
import 'shell/shell_menu.dart';

/// The address of the page [router] shows now: the page on top (a pushed
/// page's own address), after every redirect. The address the router was
/// last asked for is reported to the platform only after the frame; until
/// then it may still be the one a redirect left.
Uri currentRouteOf(GoRouter router) {
  final config = router.routerDelegate.currentConfiguration;
  if (config.matches.isEmpty) return router.routeInformationProvider.value.uri;
  RouteMatchBase last = config.matches.last;
  while (last is ShellRouteMatch && last.matches.isNotEmpty) {
    last = last.matches.last;
  }
  return last is ImperativeRouteMatch ? last.matches.uri : config.uri;
}

/// Who owns a route: the crumbs that name it (group, entry), the entry the
/// navigation highlights (null: none, the place is not offered to this
/// person), and whether it is a navigation root (no back arrow when the menu
/// opens it).
typedef RouteOwner = ({List<DeskCrumb> crumbs, DrawerEntry? entry, bool root});

/// The map, read from the navigation one person is offered.
extension RouteOwnership on ShellMenu {
  /// Who owns [path] (no query).
  RouteOwner ownerOf(String path) {
    final crumbs = crumbsOf(path);
    return (
      crumbs: crumbs,
      entry: crumbs.lastOrNull?.entry,
      root: isNavigationRoot(path),
    );
  }

  /// Whether a menu entry opens [path] itself: the page is where the
  /// navigation leads, not one opened over another.
  bool isNavigationRoot(String path) => [
    ...navigation,
    ...account,
    for (final g in groups) ...g.everyEntry,
  ].any((e) => e.route != null && Uri.parse(e.route!).path == path);
}
