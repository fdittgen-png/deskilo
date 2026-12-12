// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/dashboard_grid.dart';

/// Variable-height cards keep linked booking conflicts directly under their room.
class SessionSetupGrid extends StatelessWidget {
  const SessionSetupGrid({required this.active, required this.retired, super.key});

  final List<Widget> active;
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (active.isNotEmpty) grid(active),
        if (retired.isNotEmpty) ...[
          if (active.isNotEmpty) const FormGap.large(),
          Text(context.l10n.sessionRetiredSection, style: theme.textTheme.titleSmall),
          const FormGap.small(),
          grid(retired),
        ],
      ],
    );
  }
}
