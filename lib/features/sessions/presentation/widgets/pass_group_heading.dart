// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands over the passes of one activity, wherever they are kept, sold or bought.
import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../domain/passes_by_activity.dart';
import '../session_leader_words.dart' show leaderNamesJoined;

/// The words over [group]: the name of its activity or category, or that it is for several activities or for all; null
/// where nothing stands over it.
String? passGroupTitle(AppLocalizations l10n, PassGroup<Object?> group) => switch (group.heading) {
  PassHeading.named => leaderNamesJoined(l10n, group.categories.map((c) => c.label)),
  PassHeading.severalActivities => l10n.sessionPassesSeveralActivities,
  PassHeading.allActivities => l10n.sessionPassesAllActivities,
  PassHeading.none => null,
};

/// A heading inside a list of cards or choices, which a screen reader announces as one.
class PassGroupHeading extends StatelessWidget {
  const PassGroupHeading(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(title, style: Theme.of(context).textTheme.titleSmall),
  );
}
