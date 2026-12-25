// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The question before a new recurring cost of a supplier that has a running contract: is this one of its bills?
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/recurring_cost.dart';
import 'recurring_cost_texts.dart';

/// The answer to the question: the contract [cost] it belongs to, or none of them.
typedef RunningCostAnswer = ({RecurringCost? cost});

/// Asks whether the bill belongs to one of the [running] contracts; null when the person cancels.
Future<RunningCostAnswer?> askRunningCost(BuildContext context, List<RecurringCost> running) => showAppDialog<RunningCostAnswer>(
  context: context,
  builder: (_) => _RunningCostQuestion(running),
);

/// Each running contract by its title and amount, and "Another one".
class _RunningCostQuestion extends StatelessWidget {
  const _RunningCostQuestion(this.running);

  final List<RecurringCost> running;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    void answer(RecurringCost? cost) => Navigator.of(context).pop((cost: cost));
    return AlertDialog(
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Text(l10n.recurringCostMatchFirst),
          for (final cost in running)
            FilledButton.tonal(
              key: ValueKey('recurring-match-${cost.id}'),
              onPressed: () => answer(cost),
              child: Text(l10n.recurringCostMatchTo(cost.title, recurringPriceText(l10n, format, cost.next))),
            ),
          OutlinedButton(
            key: const ValueKey('recurring-another'),
            onPressed: () => answer(null),
            child: Text(l10n.recurringCostAnotherOne),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('recurring-match-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
      ],
    );
  }
}
