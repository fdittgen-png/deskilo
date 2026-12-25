// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me's menus. A button opens its entries where it stands, as the three dots of the calendar do; a choice that needs a title
// of its own ("My review", "Move to group") stands in the peek. The first entry that can be chosen takes the focus, the
// arrows walk them, Enter chooses, Esc closes; a screen reader hears each entry, whether it is the chosen one and whether it
// can be used.
import 'package:flutter/material.dart';

import '../app_sheet.dart';
import 'me_peek.dart';
import 'me_tokens.dart';

/// One entry of a menu; choosing it answers [value].
class MeMenuEntry<T> {
  const MeMenuEntry({
    required this.key,
    required this.value,
    required this.child,
    this.enabled = true,
    this.checked,
    this.startsGroup = false,
  });

  final Key key;
  final T value;
  final Widget child;
  final bool enabled;

  /// Whether it is the choice that holds now; null in a menu of acts.
  final bool? checked;

  /// Drawn after a line: it opens the next group of the menu.
  final bool startsGroup;
}

/// A button that opens [entries] at its own place and hands the chosen value to [onSelected].
class MeMenuButton<T> extends StatelessWidget {
  const MeMenuButton({
    super.key,
    required this.tooltip,
    required this.entries,
    required this.onSelected,
    this.icon = Icons.more_vert,
    this.child,
    this.note,
  });

  /// What the button does, for a pointer and a screen reader.
  final String tooltip;

  /// The entries in order.
  final List<MeMenuEntry<T>> entries;
  final ValueChanged<T> onSelected;
  final IconData icon;

  /// Drawn in place of the [icon].
  final Widget? child;

  /// A fact above the entries, which cannot be chosen.
  final Widget? note;

  @override
  Widget build(BuildContext context) {
    final first = entries.where((entry) => entry.enabled).firstOrNull;
    return MenuAnchor(
      menuChildren: [
        if (note case final fact?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4, vertical: MeSpace.s2),
            child: fact,
          ),
        for (final entry in entries) ...[
          if (entry.startsGroup) const Divider(),
          _Item(entry: entry, first: identical(entry, first), onSelected: onSelected),
        ],
      ],
      builder: (context, menu, _) => _button(context, () => menu.isOpen ? menu.close() : menu.open()),
    );
  }

  /// Its icon, or [child] with the same act.
  Widget _button(BuildContext context, VoidCallback open) {
    final own = child;
    if (own == null) {
      return IconButton(
        tooltip: tooltip,
        icon: Icon(icon),
        color: MeTokens.of(context).secondaryText,
        // recorder-key-exempt: the menu's own key names its button
        onPressed: open,
      );
    }
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        // recorder-key-exempt: the menu's own key names its button
        child: InkWell(onTap: open, borderRadius: MeRadius.pillAll, child: own),
      ),
    );
  }
}

/// An entry of a menu at its button; the one that holds has its tick.
class _Item<T> extends StatelessWidget {
  const _Item({required this.entry, required this.first, required this.onSelected});

  final MeMenuEntry<T> entry;
  final bool first;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      checked: entry.checked,
      inMutuallyExclusiveGroup: entry.checked == null ? null : true,
      child: MenuItemButton(
        key: entry.key,
        autofocus: first,
        leadingIcon: entry.checked == null
            ? null
            : SizedBox.square(
                dimension: MeSpace.s5,
                child: entry.checked! ? Icon(Icons.check_rounded, color: MeTokens.of(context).accent) : null,
              ),
        onPressed: entry.enabled ? () => onSelected(entry.value) : null,
        child: entry.child,
      ),
    ),
  );
}

/// A choice among [entries] under a [title], in the peek: opened from another menu, or where its words need the room.
class MeChoiceSheet<T> extends StatelessWidget {
  const MeChoiceSheet({super.key, required this.title, required this.entries});

  final String title;
  final List<MeMenuEntry<T>> entries;

  /// Answers what was chosen, in a record: an entry whose value is null is still a choice.
  static Future<(T,)?> show<T>(
    BuildContext context, {
    required String title,
    required List<MeMenuEntry<T>> entries,
  }) => showAppSheet<(T,)>(
    context: context,
    isScrollControlled: true,
    builder: (_) => MeChoiceSheet<T>(title: title, entries: entries),
  );

  @override
  Widget build(BuildContext context) {
    final first = entries.where((entry) => entry.enabled).firstOrNull;
    return MeSheet(
      key: const ValueKey('me-choice'),
      title: title,
      closeKey: const ValueKey('me-choice-close'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: MeSpace.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final entry in entries) ...[
              if (entry.startsGroup) const Divider(),
              MergeSemantics(
                child: Semantics(
                  checked: entry.checked,
                  inMutuallyExclusiveGroup: entry.checked == null ? null : true,
                  child: ListTile(
                    key: entry.key,
                    autofocus: identical(entry, first),
                    enabled: entry.enabled,
                    minTileHeight: MeLayout.minTarget,
                    title: entry.child,
                    trailing: entry.checked ?? false
                        ? Icon(Icons.check_rounded, color: MeTokens.of(context).accent)
                        : null,
                    onTap: entry.enabled ? () => Navigator.of(context).pop((entry.value,)) : null,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
