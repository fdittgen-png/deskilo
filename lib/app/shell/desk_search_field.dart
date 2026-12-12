// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4936 — on a large desk the search stands in the top bar as a field: a
// button shaped like a search field that reads "Search" and shows the key
// the platform opens it with (⌘K on a Mac, Ctrl+K elsewhere), from the one
// list of the app's keys, so it says what the keys overlay (`?`) says. It
// opens the same search window as the key and the icon. Where room runs out
// the bar shows the icon instead (desk_top_bar.dart).
import 'package:flutter/material.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/shortcuts/app_shortcuts.dart';
import '../../core/theme/app_spacing.dart';

/// How wide the field stands in the bar.
const double deskSearchFieldWidth = 240;

/// The search, shaped as a field, for the desk's top bar.
class DeskSearchField extends StatelessWidget {
  const DeskSearchField({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shortcut = appShortcut(
      AppShortcutId.search,
    ).chords.first.label(theme.platform);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
      child: SizedBox(
        width: deskSearchFieldWidth - 2 * AppSpacing.xs,
        height: kMinInteractiveDimension - AppSpacing.xs,
        child: Semantics(
          button: true,
          label: l10n.searchFieldName(shortcut),
          excludeSemantics: true,
          child: OutlinedButton(
            key: const ValueKey('shell-search-field'),
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              foregroundColor: scheme.onSurfaceVariant,
              backgroundColor: scheme.surfaceContainerHighest,
              side: BorderSide(color: scheme.outlineVariant),
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              alignment: AlignmentDirectional.centerStart,
            ),
            child: Row(
              children: [
                const Icon(Icons.search, size: 20),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    l10n.invoicingSearch,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  shortcut,
                  key: const ValueKey('shell-search-field-shortcut'),
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
