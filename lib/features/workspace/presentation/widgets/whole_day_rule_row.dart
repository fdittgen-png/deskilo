// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/half_day_rule.dart';
import '../../providers/workspace_providers.dart';

/// Says beside the working hours, which divide a day into its halves, that a day is counted by the time booked on it, and
/// from which day on. Nothing where the rule holds from the beginning of the business, or where its server does not know it.
class WholeDayRuleRow extends ConsumerWidget {
  const WholeDayRuleRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final from = ref.watch(currentWorkspaceProvider.select((w) => w.value?.wholeDayCountsTwoFrom));
    if (from == null || !from.isAfter(HalfDayRule.sinceEver)) return const SizedBox.shrink();
    final day = ref.watch(appFormatProvider).calendarDay(from);
    return Padding(
      padding: AppSpacing.lgH,
      child: Text(
        context.l10n.availabilityWholeDayRule(day),
        key: const ValueKey('availability-whole-day-rule'),
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}
