// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup step "invoice numbering": the invoice series' own card from the
// number sequences screen (format, live next number, Save), and beside it
// the number the next invoice will carry, formatted by the series itself
// from the stored next value. Below it, the credit-note series' card: until
// it is saved, credit notes take invoice numbers (#2356, #4860). Nothing here draws a number: the database
// takes one only when an invoice is issued. Saving names first what the
// first invoice fixes: its number, a series that never goes back, a date
// that stays unless the prefix or suffix changes with it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/lock_confirm.dart';
import '../../../../core/ui/setup_step_layout.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../providers/money_providers.dart';
import '../screens/number_sequences_screen.dart';

class SetupNumberingStep extends ConsumerWidget {
  const SetupNumberingStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(numberSequencesProvider)) {
        AsyncValue(hasValue: true, :final value) => _page(
          context,
          ref,
          _seriesOf(value, NumberJournal.invoice),
          _seriesOf(value, NumberJournal.creditNote),
        ),
        AsyncError(:final error) => Padding(
          padding: AppSpacing.lgAll,
          child: ReadFailureBanner(
            key: const ValueKey('setup-numbering-failed'),
            error: error,
            onRetry: () => ref.invalidate(numberSequencesProvider),
          ),
        ),
        _ => const LoadingView(),
      };

  // #4860 — the stored series of a journal, else its default.
  static NumberSequence _seriesOf(
    List<NumberSequence>? stored,
    NumberJournal journal,
  ) =>
      (stored ?? const <NumberSequence>[])
          .where((s) => s.kind == journal)
          .firstOrNull ??
      NumberSequence.defaultsFor(journal.wire);

  Widget _page(
    BuildContext context,
    WidgetRef ref,
    NumberSequence invoice,
    NumberSequence creditNote,
  ) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return SetupStepLayout(
      form: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.setupStepHint('numbering')),
          const FormGap.large(),
          InlineBanner(
            key: const ValueKey('setup-numbering-lock'),
            icon: Icons.lock_outline,
            severity: InlineBannerSeverity.info,
            text: l10n.setupGrowNumberingLock,
          ),
          const FormGap(),
          NumberSequenceCard(
            sequence: invoice,
            confirmSave: (draft) => confirmBeforeLock(
              context,
              l10n.setupLockNumberingConfirm(
                draft.format(draft.nextValue, ref.read(clockProvider).now()),
              ),
            ),
          ),
          // #4860 — credit notes take invoice numbers until their own
          // series is saved (#2356); the guide proposes that choice here.
          const FormGap.large(),
          NumberSequenceCard(sequence: creditNote),
        ],
      ),
      preview: Column(
        key: const ValueKey('setup-numbering-preview'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.setupGrowNumberingPreviewNote),
          const FormGap.small(),
          Text(
            invoice.format(invoice.nextValue, ref.watch(clockProvider).now()),
            key: const ValueKey('setup-numbering-next'),
            style: theme.textTheme.titleLarge?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const FormGap.small(),
          Text(
            l10n.setupGrowNumberingNothingTaken,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
