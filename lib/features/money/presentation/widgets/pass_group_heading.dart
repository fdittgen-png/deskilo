// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands over the passes of one activity, wherever they are kept, sold or bought.
import 'package:flutter/material.dart';

import '../../../../core/l10n/names_joined.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/passes_by_activity.dart';

/// The words over [group]: the name of its activity or category, or that it is for several activities or for all; null
/// where nothing stands over it.
String? passGroupTitle(AppLocalizations l10n, PassGroup<Object?> group) => switch (group.heading) {
  PassHeading.named => namesJoined(l10n, group.categories.map((c) => c.label)),
  PassHeading.severalActivities => l10n.sessionPassesSeveralActivities,
  PassHeading.allActivities => l10n.sessionPassesAllActivities,
  PassHeading.none => null,
};

/// A heading inside a list of cards or choices, which a screen reader announces as one.
class PassGroupHeading extends StatelessWidget {
  const PassGroupHeading(this.title, {this.inSection = false, super.key});

  final String title;

  /// Under the title of a section, which it must not be taken for: smaller and quieter than that.
  final bool inSection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Text(
        title,
        style: inSection
            ? theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)
            : theme.textTheme.titleSmall,
      ),
    );
  }
}
