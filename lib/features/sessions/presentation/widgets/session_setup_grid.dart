// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/dashboard_grid.dart';
import '../../../money/presentation/widgets/pass_group_heading.dart';

/// Cards that stand together, under a heading or, with null, under none.
typedef SetupGroup = ({String? heading, List<Widget> cards});

/// Variable-height cards keep linked booking conflicts directly under their room.
class SessionSetupGrid extends StatelessWidget {
  /// The cards in use as one list.
  SessionSetupGrid({required List<Widget> active, required this.retired, super.key})
    : groups = [(heading: null, cards: active)];

  /// The cards in use in [groups], one under the other.
  const SessionSetupGrid.grouped({required this.groups, required this.retired, super.key});

  final List<SetupGroup> groups;
  final List<Widget> retired;

  // content-fit: space for a name, terms and the archive action at normal text size.
  static const double _cardWidth = 360;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final font = theme.textTheme.bodyMedium!.fontSize!;
    final scale = MediaQuery.textScalerOf(context).scale(font) / font;
    Widget grid(List<Widget> cards) => DashboardGrid(
      minTileWidth: scale > 1 ? _cardWidth * scale : _cardWidth,
      children: cards,
    );
    final shown = [for (final group in groups) if (group.cards.isNotEmpty) group];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, group) in shown.indexed) ...[
          if (i > 0) const FormGap.large(),
          if (group.heading case final heading?) ...[PassGroupHeading(heading), const FormGap.small()],
          grid(group.cards),
        ],
        if (retired.isNotEmpty) ...[
          if (shown.isNotEmpty) const FormGap.large(),
          Text(context.l10n.sessionRetiredSection, style: theme.textTheme.titleSmall),
          const FormGap.small(),
          grid(retired),
        ],
      ],
    );
  }
}
