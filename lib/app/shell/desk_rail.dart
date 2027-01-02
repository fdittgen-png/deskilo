// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3603 — the desk's rail: the business's navigation in a narrow column,
// each destination an icon over its short label, each group an icon that
// opens its entries as a flyout. The same destinations and groups as the
// drawer and the sidebar (shell_nav_groups.dart), never a second table.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../../core/l10n/context_l10n.dart';
import '../../core/looking_around/look_environment.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../features/profile/presentation/widgets/personal_avatar.dart';
import '../../features/workspace/domain/workspace.dart';
import '../../features/workspace/presentation/widgets/workspace_avatar.dart';
import 'house_switch.dart';
import 'menu_link.dart';
import 'shell_drawer_entries.dart';
import 'shell_nav_groups.dart';

/// The rail. [badgeOf] is the count an entry carries (0 for none).
/// A cache extent far beyond any rail: every item of it is built.
const double _everyItem = 100000;

class DeskRail extends StatefulWidget {
  const DeskRail({
    required this.destinations,
    required this.groups,
    required this.account,
    required this.active,
    required this.badgeOf,
    required this.onBackToMe,
    this.current,
    this.houses = const [],
    this.onHouse,
    super.key,
  });

  final List<DrawerEntry> destinations;
  final List<NavGroup> groups;
  final List<DrawerEntry> account;
  /// #4836 — the one entry that owns the page shown, and its place.
  final NavActive active;
  final int Function(DrawerEntry) badgeOf;
  final VoidCallback onBackToMe;

  /// #4129 -- the business one is in, listed first among the houses where
  /// there are other houses, and marked as the current one.
  final Workspace? current;

  /// #4006 — the other houses of the organisation, one tap away.
  final List<Workspace> houses;
  final ValueChanged<Workspace>? onHouse;

  @override
  State<DeskRail> createState() => _DeskRailState();
}

class _DeskRailState extends State<DeskRail> {
  /// #4836 — the group whose flyout is open: while it lists the page shown,
  /// its row there is the highlighted one, not the first level's.
  final _open = ValueNotifier<String?>(null);

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  NavActive get active => widget.active;

  /// Whether [e] is the one highlighted row of the rail itself.
  bool _current(DrawerEntry e) {
    if (e.key != active.entry) return false;
    final open = _open.value;
    return open == null ||
        !widget.groups.any((g) => g.id == open && g.holds(active));
  }

  /// A house: its name in whole words, announced and explained as
  /// `Name — Country · CUR`.
  Widget _houseItem(
    BuildContext context,
    Workspace house, {
    bool selected = false,
  }) {
    final full = houseLabel(context.l10n, house);
    final onHouse = widget.onHouse;
    return _RailItem(
      key: ValueKey('rail-house-${house.id}'),
      icon: WorkspaceAvatar(workspace: house, radius: 12),
      label: full,
      shown: _WholeWords(text: house.name),
      selected: selected,
      onTap: onHouse == null || selected ? null : () => onHouse(house),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final DeskRail(:houses, :current, :groups, :account) = widget;
    Widget item(DrawerEntry e) => ValueListenableBuilder(
      valueListenable: _open,
      builder: (context, _, _) => MenuLink(
        address: e.address,
        onTap: e.onTap,
        builder: (onTap) => _RailItem(
          key: ValueKey('rail-${e.key}'),
          icon: Icon(e.icon),
          label: e.label,
          selected: _current(e),
          badge: widget.badgeOf(e),
          onTap: onTap,
        ),
      ),
    );
    return Material(
      key: const ValueKey('desk-rail'),
      color: theme.colorScheme.surfaceContainerLow,
      child: SafeArea(
        // #4836 — the way back to Me and the business one is in stay above
        // the list: a long rail scrolls under them.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FocusTraversalGroup(
              child: Padding(
                key: const ValueKey('rail-head'),
                padding: const EdgeInsetsDirectional.only(
                  start: AppSpacing.xs,
                  top: AppSpacing.xs,
                  end: AppSpacing.xs,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // a visitor looks at businesses; the made-up person's own layer is none of them
                    if (LookEnvironment.maybeOf(context) == null) _RailItem(
                      key: const ValueKey('rail-back-to-me'),
                      icon: const PersonalAvatar(),
                      label: context.l10n.spaceBackToMe,
                      onTap: widget.onBackToMe,
                    ),
                    if (houses.isNotEmpty && current != null)
                      _houseItem(context, current, selected: true),
                  ],
                ),
              ),
            ),
            Expanded(
              // Its own traversal group: Tab walks the list in its order
              // while it scrolls under the fixed head. Every item stays built:
              // a lazy list drops its first items once Tab has walked past its
              // cache, and a focus stop that was disposed can no longer be the
              // one Tab comes back to (#4279).
              child: FocusTraversalGroup(
                child: ListView(
                  scrollCacheExtent: const ScrollCacheExtent.pixels(_everyItem),
                  padding: AppSpacing.xsAll,
                  children: [
                    for (final house in houses) _houseItem(context, house),
                    const Divider(),
                    for (final e in widget.destinations) item(e),
                    const Divider(),
                    for (final g in groups)
                      if (!g.isEmpty)
                        _RailGroup(
                          group: g,
                          active: active,
                          onOpen: (open) => _open.value = open
                              ? g.id
                              : (_open.value == g.id ? null : _open.value),
                        ),
                    const Divider(),
                    for (final e in account) item(e),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One destination: the icon over its label, the whole cell one target.
class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.shown,
    this.selected = false,
    this.badge = 0,
    super.key,
  });

  final Widget icon;
  final String label;

  /// What is drawn under the icon when it is not [label] as plain text; the
  /// tooltip and the assistive name stay [label] (#4129).
  final Widget? shown;
  final VoidCallback? onTap;
  final bool selected;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final item = Semantics(
      selected: selected,
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppRadius.mdAll,
        child: Padding(
          padding: AppSpacing.xsAll,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: selected ? scheme.secondaryContainer : null,
                  borderRadius: AppRadius.lgAll,
                ),
                child: Padding(
                  padding: AppSpacing.xsAll,
                  child: badge > 0
                      ? Badge.count(count: badge, maxCount: 99, child: icon)
                      : icon,
                ),
              ),
              shown ??
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall,
                  ),
            ],
          ),
        ),
      ),
    );
    // Its own node, inside the list or in the fixed head above it (#4836).
    return Semantics(
      container: true,
      child: shown == null
          ? item
          : Tooltip(message: label, excludeFromSemantics: true, child: item),
    );
  }
}

/// #4129 -- [text] in at most two lines of whole words: a word that does not
/// fit its line is scaled down, never cut, and what does not fit two lines is
/// left out with an ellipsis after the last whole word. The full name is the
/// item's tooltip and its name to assistive technology.
class _WholeWords extends StatelessWidget {
  const _WholeWords({required this.text});

  static const int lines = 2;
  static const String ellipsis = '…';

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        double width(String line) {
          final painter = TextPainter(
            text: TextSpan(text: line, style: style),
            textDirection: direction,
            textScaler: scaler,
          )..layout();
          final w = painter.width;
          painter.dispose();
          return w;
        }

        final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
        final rows = <String>[];
        var rest = words.toList();
        while (rest.isNotEmpty && rows.length < lines) {
          var row = rest.first;
          var used = 1;
          while (used < rest.length &&
              width('$row ${rest[used]}') <= constraints.maxWidth) {
            row = '$row ${rest[used]}';
            used++;
          }
          rest = rest.sublist(used);
          rows.add(row);
        }
        if (rest.isNotEmpty) rows[rows.length - 1] = '${rows.last}$ellipsis';
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, row) in rows.indexed)
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  row,
                  key: ValueKey('rail-house-line-$i'),
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  style: style,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A group: its icon and title open its entries beside the rail, its daily
/// pages first, then Reports and Setup each as a heading with its entries
/// under it: a flyout is transient and has the height, so nothing in it waits
/// behind a submenu (#4836).
class _RailGroup extends StatelessWidget {
  const _RailGroup({
    required this.group,
    required this.active,
    required this.onOpen,
  });

  final NavGroup group;
  final NavActive active;

  /// Told when the flyout opens (true) and closes (false).
  final ValueChanged<bool> onOpen;

  /// [g]'s entries and levels; [under]: drawn under a level's heading, one
  /// step further in (#4836). A page in a flyout has no icon: only the first
  /// level does.
  List<Widget> _children(BuildContext context, NavGroup g, {bool under = false}) {
    final scheme = Theme.of(context).colorScheme;
    final indent = under
        ? const EdgeInsetsDirectional.only(
            start: AppSpacing.md + AppSpacing.lg,
            end: AppSpacing.md,
          )
        : null;
    return [
      for (final e in g.entries)
        MenuLink(address: e.address, onTap: e.onTap, builder: (onTap) => MenuItemButton(
          key: ValueKey('rail-${e.key}'),
          // The page the person is on, marked as the drawer marks it.
          style: e.key == active.entry
              ? MenuItemButton.styleFrom(
                  backgroundColor: scheme.secondaryContainer,
                  foregroundColor: scheme.onSecondaryContainer,
                  iconColor: scheme.onSecondaryContainer,
                  padding: indent,
                )
              : MenuItemButton.styleFrom(padding: indent),
          onPressed: onTap,
          child: Text(e.label),
        )),
      for (final s in g.sub.where((s) => !s.isEmpty)) ...[
        _RailLevelHeading(
          key: ValueKey('rail-group-${s.id}'),
          title: s.title,
        ),
        ..._children(context, s, under: true),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => MenuAnchor(
    onOpen: () => onOpen(true),
    onClose: () => onOpen(false),
    alignmentOffset: const Offset(AppSpacing.xs, 0),
    style: const MenuStyle(
      alignment: AlignmentDirectional.topEnd,
    ),
    menuChildren: _children(context, group),
    builder: (context, controller, _) => _RailItem(
      key: ValueKey('rail-group-${group.id}'),
      icon: Icon(group.icon),
      label: group.title,
      // A main activity's page leaves its group as it was (#4836).
      selected: group.opensAt(active),
      onTap: () =>
          controller.isOpen ? controller.close() : controller.open(),
    ),
  );
}

/// The heading of a second level in a group's flyout: quieter than an
/// entry, and not a control.
class _RailLevelHeading extends StatelessWidget {
  const _RailLevelHeading({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.xs,
        ),
        child: Text(
          title,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
