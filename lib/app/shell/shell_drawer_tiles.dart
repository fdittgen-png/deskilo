// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — the two widgets the drawer is made of: one destination and one
// collapsible group of them, which also draws a group's second levels. They
// were closures inside ShellDrawer.build.
//
// #4836 — the indent says the level: a first-level row has an icon and its
// text after it; a group's pages and its folds (Reports, Setup) start in the
// column of the group's title, with no icon; a page of a fold one step
// further. A module's title wraps rather than being cut and is bold while
// open; no chevron takes the primary colour; a fold carries the count of its
// pages. One module is open at a time ([ModuleFolds]). The first level is in
// named parts ([MenuPartLabel]).
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import 'menu_link.dart';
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
    return MenuLink(address: e.address, onTap: e.onTap, builder: (onTap) => ListTile(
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
      onTap: onTap,
    ));
  }
}

/// How a module folds beside the others: the controller of its fold, and
/// what follows when the person opens it.
typedef ModuleFold = ({ExpansibleController controller, VoidCallback onOpen});

/// Keeps one module of the menu open at a time: opening one folds every
/// other, except one that holds the page shown or that the table keeps open.
class ModuleFolds extends StatefulWidget {
  const ModuleFolds({required this.builder, super.key});

  /// Builds the menu; `fold(group, keep: …)` gives a module its fold, [keep]
  /// whether it stays open when another opens.
  final Widget Function(
    BuildContext context,
    ModuleFold Function(NavGroup group, {required bool keep}) fold,
  )
  builder;

  @override
  State<ModuleFolds> createState() => _ModuleFoldsState();
}

class _ModuleFoldsState extends State<ModuleFolds> {
  // One per module and opening state: a module drawn open for the page shown
  // and the same module drawn folded are two tiles, as before (DrawerGroup's
  // key).
  final _folds = <String, ExpansibleController>{};
  final _kept = <String>{};

  ModuleFold _fold(NavGroup group, {required bool keep}) {
    keep ? _kept.add(group.id) : _kept.remove(group.id);
    final id = group.id;
    return (
      controller: _folds.putIfAbsent('$id-$keep', ExpansibleController.new),
      onOpen: () {
        for (final MapEntry(:key, value: fold) in _folds.entries) {
          final other = key.substring(0, key.lastIndexOf('-'));
          if (other == id || _kept.contains(other) || !fold.isExpanded) {
            continue;
          }
          fold.collapse();
        }
      },
    );
  }

  @override
  void dispose() {
    for (final fold in _folds.values) {
      fold.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _fold);
}

/// A titled [group] of entries, or a second level of one; nothing at all
/// when it has none. [tile] draws an entry at its depth.
class DrawerGroup extends StatelessWidget {
  const DrawerGroup({
    required this.group,
    required this.tile,
    required this.expanded,
    this.after = const [],
    this.fold,
    super.key,
  });

  final NavGroup group;

  /// Whether it is shown open before the person folds or unfolds it.
  final bool expanded;

  /// Widgets after the entries: the second levels of the group.
  final List<Widget> after;
  final Widget Function(DrawerEntry entry, int depth) tile;

  /// A module's place among the others ([ModuleFolds]); null for a fold of
  /// its own, a second level.
  final ModuleFold? fold;

  String get id => group.id;
  String get title => group.title;

  /// Null for a fold of a module: a quieter heading in the column of its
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
    final fold = this.fold;
    final quietIcon = theme.colorScheme.onSurfaceVariant;
    return ListTileTheme.merge(
      horizontalTitleGap: AppSpacing.md,
      minLeadingWidth: 24,
      child: ExpansionTile(
        key: PageStorageKey('drawer-group-$id-$expanded'),
        initiallyExpanded: expanded,
        controller: fold?.controller,
        onExpansionChanged: fold == null
            ? null
            : (open) => open ? fold.onOpen() : null,
        dense: icon == null,
        tilePadding: EdgeInsetsDirectional.only(
          start: _rowStart(icon == null ? 1 : 0),
          end: AppSpacing.md,
        ),
        leading: icon == null ? null : Icon(icon),
        title: icon == null
            ? _FoldTitle(id: id, title: title, count: group.everyEntry.length)
            : _ModuleTitle(title: title, open: fold?.controller, expanded: expanded),
        iconColor: quietIcon,
        collapsedIconColor: quietIcon,
        textColor: theme.colorScheme.onSurface,
        collapsedTextColor: theme.colorScheme.onSurface,
        shape: const Border(),
        collapsedShape: const Border(),
        children: children,
      ),
    );
  }
}

/// A module's title: never cut (it wraps onto a second line), bold while the
/// module is open.
class _ModuleTitle extends StatelessWidget {
  const _ModuleTitle({required this.title, required this.open, required this.expanded});

  final String title;

  /// The module's fold; null: [expanded] tells whether it is open.
  final ExpansibleController? open;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final open = this.open;
    Widget text({required bool bold}) => Text(
      title,
      style: bold ? const TextStyle().strong : null,
    );
    if (open == null) return text(bold: expanded);
    return ListenableBuilder(
      listenable: open,
      builder: (context, _) => text(bold: open.isExpanded),
    );
  }
}

/// A fold of a module (Reports, Setup): its quieter heading, with the number
/// of pages it holds.
class _FoldTitle extends StatelessWidget {
  const _FoldTitle({required this.id, required this.title, required this.count});

  final String id;
  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.labelMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Row(
      children: [
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: quiet,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text('$count', key: ValueKey('drawer-level-count-$id'), style: quiet),
      ],
    );
  }
}

/// #4836 — the label over a part of the menu's first level (Manage, This
/// space): small capitals, not a control.
class MenuPartLabel extends StatelessWidget {
  const MenuPartLabel({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      label: label,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        child: Text(
          label.toUpperCase(),
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }
}

/// #4836 — rebuilds with whether [fold] is open: a main activity's row is
/// highlighted only while the module that also holds it is folded. A module
/// sets its fold while it is built (restored or first drawn): the row then
/// follows on the next frame, never in the middle of a build.
class FoldWatch extends StatefulWidget {
  const FoldWatch({required this.fold, required this.builder, super.key});

  final ExpansibleController fold;
  final Widget Function(BuildContext context, {required bool open}) builder;

  @override
  State<FoldWatch> createState() => _FoldWatchState();
}

class _FoldWatchState extends State<FoldWatch> {
  @override
  void initState() {
    super.initState();
    widget.fold.addListener(_changed);
  }

  @override
  void didUpdateWidget(FoldWatch old) {
    super.didUpdateWidget(old);
    if (old.fold == widget.fold) return;
    old.fold.removeListener(_changed);
    widget.fold.addListener(_changed);
  }

  void _changed() {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.fold.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, open: widget.fold.isExpanded);
}
