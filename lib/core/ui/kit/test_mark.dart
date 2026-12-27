// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../l10n/context_l10n.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_typography.dart';
import '../../theme/status_colors.dart';
import 'kit_metrics.dart';

/// The mark of a test business beside its name: the sign, the word and the colour of test data, the same wherever a
/// name stands. A real business has no such mark.
class TestMark extends StatelessWidget {
  const TestMark({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = AppEnvironmentColors.developmentOf(theme.brightness);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: KitMetrics.chipInset, vertical: KitMetrics.hairline),
      decoration: BoxDecoration(
        border: Border.all(color: tone.withValues(alpha: .6)),
        borderRadius: AppRadius.smAll,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.science_outlined, size: 12, color: tone),
          const SizedBox(width: KitMetrics.hairline * 2),
          Text(context.l10n.profilesPairDev, style: theme.textTheme.labelSmall?.strong.copyWith(color: tone)),
        ],
      ),
    );
  }
}
