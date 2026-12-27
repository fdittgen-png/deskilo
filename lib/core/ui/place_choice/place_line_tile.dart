// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of the tree of places: a place on the plan, and a chosen one that left it.
import 'package:flutter/material.dart';

import '../../l10n/context_l10n.dart';
import '../../places/place_choice.dart';
import '../../theme/app_spacing.dart';

/// A finger's height, also for a line of one word.
const double _touchHeight = 48;

/// One place of the tree: its name, its kind with what else is said of it, its tick or mark, and the button that folds what
/// is part of it. A place that only stands above others folds with a tap anywhere on its line.
class PlaceLineTile extends StatelessWidget {
  const PlaceLineTile({
    required this.line,
    required this.several,
    required this.details,
    required this.onTap,
    required this.onFold,
    super.key,
  });

  final PlaceLine line;
  final bool several;

  /// What is said under the name, the kind first.
  final List<String> details;
  final VoidCallback onTap;
  final VoidCallback onFold;

  /// The name and what is said of the place, as a line that can be ticked, chosen or only folded.
  Widget _tile(BuildContext context) {
    final title = Text(line.place.name);
    final subtitle = Wrap(spacing: AppSpacing.sm, children: [for (final d in details) Text(d)]);
    if (several && line.choosable) {
      return CheckboxListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: line.mark != PlaceMark.free,
        title: title,
        subtitle: subtitle,
        onChanged: line.mark == PlaceMark.included ? null : (_) => onTap(),
      );
    }
    final chosen = line.mark == PlaceMark.chosen;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      selected: chosen,
      title: title,
      subtitle: subtitle,
      trailing: chosen ? const Icon(Icons.check) : null,
      onTap: line.choosable ? onTap : onFold,
    );
  }

  @override
  Widget build(BuildContext context) {
    final words = MaterialLocalizations.of(context);
    return Padding(
      padding: EdgeInsetsDirectional.only(start: AppSpacing.md * line.depth),
      child: ListTileTheme.merge(
        minTileHeight: _touchHeight,
        minVerticalPadding: AppSpacing.xs,
        child: Row(
          children: [
            Expanded(child: _tile(context)),
            if (line.folds)
              IconButton(
                key: ValueKey('place-fold-${line.place.id}'),
                icon: Icon(line.open ? Icons.expand_less : Icons.expand_more),
                tooltip: context.l10n.labelWithValue(
                  line.open ? words.expandedIconTapHint : words.collapsedIconTapHint,
                  line.place.name,
                ),
                onPressed: onFold,
              ),
          ],
        ),
      ),
    );
  }
}

/// A chosen place that is no longer on the plan: it stays chosen and says so, until [onTakeOff].
class GonePlaceTile extends StatelessWidget {
  const GonePlaceTile({required this.name, required this.onTakeOff, super.key});

  /// What the record calls it; empty where nothing is known of it.
  final String name;
  final VoidCallback onTakeOff;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      selected: true,
      title: Text(name.isEmpty ? l10n.placeOffPlan : name),
      subtitle: name.isEmpty ? null : Text(l10n.placeOffPlan),
      trailing: IconButton(icon: const Icon(Icons.close), tooltip: l10n.placeTakeOff, onPressed: onTakeOff),
    );
  }
}
