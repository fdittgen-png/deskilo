// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3551, #4673 -- the entries of the shell's destination table (shell_destinations.dart), one each: a branch opens
// its tab; a page of a branch (the overview, the classes) opens its location.
import '../../features/sessions/domain/studio_pages.dart';
import '../route_classes.dart' show placeOf;
import 'shell_destinations.dart';
import 'shell_drawer_entries.dart';

/// The destination table's entries.
extension NavTableEntries on DrawerEntries {
  /// The destinations of the shell's table, one entry each.
  List<DrawerEntry> navTableEntries() => [
    for (final nav
        in navs ?? [for (final b in visibleBranches) ShellNav('$b', b)])
      if (nav.location == null)
        DrawerEntry(
          'drawer-tab-${nav.branch}',
          shellBranchIcon(nav.branch),
          tabTitles[nav.branch],
          () {
            leaveDrawer(context, permanent: permanent);
            onBranch(nav.branch);
          },
          selected: currentIndex == nav.branch,
        )
      else
        DrawerEntry(
          'drawer-nav-${nav.id}',
          shellPageNavIcon(nav) ?? shellBranchIcon(nav.branch),
          // #4836 — where the studio's group shows too, the member's row
          // says what it does, so the two rows do not read the same.
          nav.id == 'classes' && studioPagesShown(features, permissions)
              ? l10n.navBookClass
              : shellPageNavLabel(nav, l10n) ?? tabTitles[nav.branch],
          () => go(nav.location!, push: false),
          // #3603 — a page placed in the tab selects it here too; never a page that only shares the tab's branch.
          selected:
              nav.selectedAt(branch: currentIndex, path: path) ||
              (nav.isTab && placeOf(path) == 'drawer-tab-${nav.branch}'),
        ),
  ];
}
