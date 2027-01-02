// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What is still open in the days an owner is about to close. It warns: the button to close stays.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../providers/closing_warnings_provider.dart';

/// The fees not invoiced and the differences of the check for [days], or that they are not known. Nothing when both are
/// known and there are none.
class ClosingWarnings extends ConsumerWidget {
  const ClosingWarnings({required this.days, super.key});

  final ClosingDays days;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final fees = ref.watch(closingOpenFeesProvider(days));
    final check = ref.watch(closingDifferencesProvider(days));
    final currency = ref.watch(currentWorkspaceProvider).value?.currencyCode;
    final (open, found) = (fees.value, check.value);
    final lines = [
      if (open != null && open.people > 0 && currency != null)
        ('open', l10n.bookPeriodsOpenFees(ref.watch(appFormatProvider).moneyIn(currency).formatMinor(open.cents), open.people)),
      if (fees.hasError || (open != null && (!open.known || (open.people > 0 && currency == null))))
        ('open-unknown', l10n.bookPeriodsOpenFeesUnknown),
      if (found != null && found.count > 0) ('differences', l10n.bookPeriodsDifferences(found.count)),
      if (check.hasError || (found != null && !found.known)) ('differences-unknown', l10n.bookPeriodsDifferencesUnknown),
    ];
    final reading = (fees.isLoading && !fees.hasError) || (check.isLoading && !check.hasError);
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (reading) const LinearProgressIndicator(key: ValueKey('book-period-warnings-reading')),
          for (final (key, text) in lines)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_outlined, color: Theme.of(context).colorScheme.error),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Text(text, key: ValueKey('book-period-$key'))),
                ],
              ),
            ),
          if (lines.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: AppSpacing.sm), child: Text(l10n.bookPeriodsCloseAnyway)),
        ],
      ),
    );
  }
}
