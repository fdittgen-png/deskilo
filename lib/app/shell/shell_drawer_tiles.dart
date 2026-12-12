// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — the two widgets the drawer is made of: one destination and one
// collapsible group of them, which also draws a group's second levels. They
// were closures inside ShellDrawer.build.
//
// #4836 — the indent says the level: a first-level row has an icon and its
// text after it; a group's pages and its second levels start in the column of
// the group's title, with no icon; a page of a second level one step further.
// A second level that opens with its group (Operations) is a label, never a
// fold: its daily pages cannot be hidden.
import 'package:flutter/material.dart';

import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import 'shell_drawer_entries.dart';
import 'shell_nav_groups.dart';

/// Where a first-level row's text starts, after its icon: a group's title,
/// its pages and its second levels start there.
const double _titleStart = AppSpacing.md + 24 + AppSpacing.md;

/// How much further a page of a second level starts than its heading.
const double _levelStep = AppSpacing.lg;

/// Where a row of [depth] starts: 0 a first-level row (its icon), 1 a page or
/// a second level of a group, 2 a page of a second level.
double _rowStart(int depth) => depth == 0
    ? AppSpacing.md
    : _titleStart + (depth - 1) * _levelStep;

/// One destination. #2313 — one line per entry: a label that wraps onto
/// three lines in a sidebar reads as fragments; it is cut with an ellipsis
/// instead and the tooltip-free full name stays in the semantics label.
class DrawerTile extends StatelessWidget {
  const DrawerTile({
    required this.entry,
    required this.selected,
    required this.badge,
    this.depth = 0,
    this.trailing,
    super.key,
  });

  final DrawerEntry entry;

  /// Whether it is the one entry that owns the page shown (#4836).
  final bool selected;

  /// Its level ([_rowStart]): only the first level carries an icon.
  final int depth;

  /// The count that badges the entry; 0 for none.
  final int badge;

  /// An explicit loading or unavailable indicator in place of a count.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    return ListTile(
      key: ValueKey(e.key),
      leading: depth == 0 ? Icon(e.icon) : null,
      title: Text(e.label, maxLines: 1, overflow: TextOverflow.ellipsis),
      contentPadding: EdgeInsetsDirectional.only(
        start: _rowStart(depth),
        end: AppSpacing.md,
      ),
      horizontalTitleGap: AppSpacing.md,
      minLeadingWidth: 24,
      selected: selected,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.mdAll),
      selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
      selectedColor: Theme.of(context).colorScheme.onSecondaryContainer,
      trailing:
          trailing ??
          (badge > 0 ? Badge.count(count: badge, maxCount: 99) : null),
      onTap: e.onTap,
    );
  }
}

/// A titled [group] of entries, or a second level of one; nothing at all
/// when it has none. [tile] draws an entry at its depth.
class DrawerGroup extends StatelessWidget {
  const DrawerGroup({
    required this.group,
    required this.tile,
    required this.expanded,
    this.after = const [],
    super.key,
  });

  final NavGroup group;

  /// Whether it is shown open before the person folds or unfolds it.
  final bool expanded;

  /// Widgets after the entries: the second levels of the group.
  final List<Widget> after;
  final Widget Function(DrawerEntry entry, int depth) tile;

  String get id => group.id;
  String get title => group.title;

  /// Null for a second level: a quieter heading in the column of its
  /// group's title, with no icon of its own.
  IconData? get icon => group.icon;
  List<DrawerEntry> get entries => group.entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty && after.isEmpty) return const SizedBox.shrink();
    final icon = this.icon;
    final theme = Theme.of(context);
    // A group's pages and levels start under its title; a level's one step on.
    final children = [
      for (final e in entries) tile(e, icon == null ? 2 : 1),
      ...after,
    ];
    final quiet = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    if (icon == null && group.open) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Padding(
              key: ValueKey('drawer-level-$id'),
              padding: const EdgeInsetsDirectional.fromSTEB(
                _titleStart,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: Text(title, style: quiet),
            ),
          ),
          ...children,
        ],
      );
    }
    return ListTileTheme.merge(
      horizontalTitleGap: AppSpacing.md,
      minLeadingWidth: 24,
      child: ExpansionTile(
        key: PageStorageKey('drawer-group-$id-$expanded'),
        initiallyExpanded: expanded,
        dense: icon == null,
        tilePadding: EdgeInsetsDirectional.only(
          start: _rowStart(icon == null ? 1 : 0),
          end: AppSpacing.md,
        ),
        leading: icon == null ? null : Icon(icon),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: icon == null ? quiet : null,
        ),
        shape: const Border(),
        collapsedShape: const Border(),
        children: children,
      ),
    );
  }
}
