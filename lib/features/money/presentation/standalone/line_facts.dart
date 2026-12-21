// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The facts of one line of a quotation or an order, as the server gave them: where the line comes from, and later its
// dates and the source of its price. One trailing area of the line row shows them all, so a new fact is an entry of
// the list a screen gives, never a new layout. Nothing here works a fact out.
import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';

/// One fact about a line: its words, the icon beside them and the key a test finds it by.
@immutable
class LineFact {
  const LineFact({required this.key, required this.icon, required this.text});

  final String key;
  final IconData icon;
  final String text;
}

/// The facts a screen gives for one line form; none for a line it knows nothing about.
typedef LineFactsOf<T> = List<LineFact> Function(T line);

/// The facts of one line, side by side, wrapping on a narrow screen; nothing at all when there are none.
class LineFactsArea extends StatelessWidget {
  const LineFactsArea({super.key, required this.facts});

  final List<LineFact> facts;

  @override
  Widget build(BuildContext context) {
    if (facts.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final f in facts)
          // the icon only marks the kind of fact: the words say it, so a screen reader reads the words alone
          Row(
            key: ValueKey(f.key),
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Icon(
                  f.icon,
                  size: quiet?.fontSize,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(child: Text(f.text, style: quiet)),
            ],
          ),
      ],
    );
  }
}
