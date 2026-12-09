// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The reminder queue's "Check first": customers whose money is held unassigned are not chased; each offers Match,
// which opens Payments for them. #4746 -- apart from the screen.
import 'package:flutter/material.dart';

import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../core/ui/kit/kit_card.dart';
import '../../../../../core/ui/kit/two_line_row.dart';
import '../../../application/reminder_queue.dart' show CheckFirstCustomer;

class ReminderCheckFirst extends StatelessWidget {
  const ReminderCheckFirst({super.key, required this.customers, required this.onMatch});

  final List<CheckFirstCustomer> customers;

  /// Null while who holds money is not known yet: Match waits.
  final ValueChanged<String>? onMatch;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final match = onMatch;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        KitLabel(l10n.reminderQueueCheckFirst),
        const SizedBox(height: AppSpacing.sm),
        RowList(
          rows: [
            for (final c in customers)
              Padding(
                key: ValueKey('reminder-queue-check-${c.customerId}'),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(child: Text(c.customerName, style: Theme.of(context).textTheme.titleSmall)),
                    FilledButton.tonal(
                      key: ValueKey('reminder-queue-match-${c.customerId}'),
                      style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                      onPressed: match == null ? null : () => match(c.customerId),
                      child: Text(l10n.invoicingActionMatch),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
