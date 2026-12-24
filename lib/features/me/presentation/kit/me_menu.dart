// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me's menu: a button that opens its entries in Me's peek, one row each with a full touch target. The first entry that
// can be chosen takes the focus, the arrows and Tab walk the rows, Enter chooses, Esc closes; a screen reader hears each
// entry, whether it is the chosen one and whether it can be used.
import 'package:flutter/material.dart';

import 'me_peek.dart';
import 'me_tokens.dart';

/// One entry of a [MeMenuButton]; choosing it answers [value].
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

/// A button that opens [entries] under [title] in the peek, and hands the chosen value to [onSelected].
class MeMenuButton<T> extends StatelessWidget {
  const MeMenuButton({
    super.key,
    required this.title,
    required this.entries,
    required this.onSelected,
    this.tooltip,
    this.icon = Icons.more_vert,
    this.child,
    this.note,
  });

  /// What the menu is about, heading its entries.
  final String title;

  /// The entries in order.
  final List<MeMenuEntry<T>> entries;
  final ValueChanged<T> onSelected;

  /// What the button does, for a pointer and a screen reader; the platform's word for a menu where none is given.
  final String? tooltip;
  final IconData icon;

  /// Drawn in place of the [icon].
  final Widget? child;

  /// A fact above the entries, which cannot be chosen.
  final Widget? note;

  /// Opens the menu and passes on what was chosen.
  Future<void> _open(BuildContext context) async {
    // Boxed, so that an entry whose value is null is still a choice.
    final picked = await MePeek.show<(T,)>(
      context,
      builder: (_) => _MenuPeek<T>(title: title, entries: entries, note: note),
    );
    if (picked != null && context.mounted) onSelected(picked.$1);
  }

  /// Draws the button: its icon, or [child] with the same act.
  @override
  Widget build(BuildContext context) {
    final words = tooltip ?? MaterialLocalizations.of(context).showMenuTooltip;
    final own = child;
    if (own == null) {
      return IconButton(
        tooltip: words,
        icon: Icon(icon),
        style: IconButton.styleFrom(
          foregroundColor: MeTokens.of(context).secondaryText,
          backgroundColor: MeTokens.none,
          side: BorderSide.none,
        ),
        // recorder-key-exempt: the menu's own key names its button
        onPressed: () => _open(context),
      );
    }
    return Tooltip(
      message: words,
      child: Semantics(
        button: true,
        // recorder-key-exempt: the menu's own key names its button
        child: InkWell(onTap: () => _open(context), borderRadius: MeRadius.controlAll, child: own),
      ),
    );
  }
}

/// The entries of a menu in the peek.
class _MenuPeek<T> extends StatelessWidget {
  const _MenuPeek({required this.title, required this.entries, this.note});

  final String title;
  final List<MeMenuEntry<T>> entries;
  final Widget? note;

  /// Draws the title, the note and one row per entry, scrolling where they do not fit.
  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final first = entries.where((e) => e.enabled).firstOrNull;
    return Material(
      key: const ValueKey('me-menu'),
      color: t.surface,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: MeSpace.s3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                title: Semantics(
                  header: true,
                  child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: t.text)),
                ),
                trailing: IconButton(
                  key: const ValueKey('me-menu-close'),
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
              if (note case final fact?)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4, vertical: MeSpace.s2),
                  child: fact,
                ),
              for (final entry in entries) ...[
                if (entry.startsGroup) Divider(color: t.decorativeBorder),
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
                      trailing: entry.checked ?? false ? Icon(Icons.check, color: t.accent) : null,
                      onTap: entry.enabled ? () => Navigator.of(context).pop((entry.value,)) : null,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
