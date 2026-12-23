// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why a check of a period has to run again, with the button that runs it. The button stands under the words: beside
// them neither fits into a dialog on a phone.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';

/// Says [text] and offers to run the check again.
class PeriodCheckAgain extends StatelessWidget {
  const PeriodCheckAgain({super.key, required this.text, required this.onRun});

  final String text;
  final VoidCallback onRun;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        liveRegion: true,
        child: Row(
          children: [
            Icon(
              Icons.sync_problem_outlined,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(text)),
          ],
        ),
      ),
      const SizedBox(height: AppSpacing.xs),
      OutlinedButton(
        key: const ValueKey('period-check-again'),
        onPressed: onRun,
        child: Text(context.l10n.periodCheckAgain),
      ),
    ],
  );
}
