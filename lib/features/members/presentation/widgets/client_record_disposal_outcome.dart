// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a confirmed disposal stands, above the lists: on its way, without an answer, refused, or done with what became
// of every record that was chosen.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/loading_view.dart';
import '../../application/client_record_disposal_commands.dart';
import '../../domain/client_record_disposal.dart';
import '../../providers/client_record_disposal_providers.dart';
import 'client_record_disposal_rows.dart';
import 'client_record_disposal_words.dart';

/// What the page shows of [stage], each part built when it is scrolled to.
List<WidgetBuilder> disposalStageItems(
  BuildContext context,
  DisposalStage stage, {
  required String? timezone,
  required VoidCallback onAskAgain,
  required VoidCallback onLeave,
}) => switch (stage) {
  DisposalChoosing(refusal: null) => const [],
  DisposalChoosing(:final refusal?) => [
    (context) => Semantics(
      liveRegion: true,
      child: InlineBanner(
        key: const ValueKey('record-disposal-refused'),
        icon: Icons.info_outline,
        text: refusal == DisposalRefusal.closed
            ? context.l10n.recordDisposalNotDoneClosed
            : context.l10n.recordDisposalNotDone,
      ),
    ),
  ],
  DisposalRunning() => [
    (context) => Semantics(liveRegion: true, child: Text(context.l10n.recordDisposalRunning)),
    (_) => const LoadingView(),
  ],
  DisposalUnanswered(:final intent, :final closed) => [
    (context) => Semantics(
      liveRegion: true,
      child: InlineBanner(
        key: const ValueKey('record-disposal-open'),
        icon: Icons.help_outline,
        text: closed ? context.l10n.recordDisposalOpenClosed : context.l10n.recordDisposalOpen,
        actionLabel: context.l10n.recordDisposalAskAgain,
        actionKey: const ValueKey('record-disposal-ask'),
        onAction: onAskAgain,
      ),
    ),
    (context) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton(
        key: const ValueKey('record-disposal-due-now'),
        onPressed: onLeave,
        child: Text(context.l10n.recordDisposalSeeDue),
      ),
    ),
    for (final due in intent.records)
      (context) => _row(due, timezone, context.l10n.recordDisposalOpenRow),
  ],
  DisposalSettled(:final intent, :final answer) => [
    (_) => _Totals(results: [for (final due in intent.records) answer.of(due.record.recordId)]),
    for (final due in intent.records)
      (context) => _row(due, timezone, disposalResultText(context.l10n, answer.of(due.record.recordId))),
    (context) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton(
        key: const ValueKey('record-disposal-close'),
        onPressed: onLeave,
        child: Text(context.l10n.commonClose),
      ),
    ),
    (_) => const Divider(),
  ],
};

/// The row of the chosen record [due] with what is [said] of it.
Widget _row(DueRecord due, String? timezone, String said) => DisposedRecordRow(
  key: ValueKey('record-disposal-result-${due.record.recordId}'),
  record: due.record,
  timezone: timezone,
  said: said,
);

/// How many of the records chosen were done, left as they are, failed or not named, and what no disposal reaches.
class _Totals extends StatelessWidget {
  const _Totals({required this.results});

  /// One result for each record chosen, so that the totals are those of the rows.
  final List<DisposalResult> results;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final untold = results.whereType<DisposalUntold>().length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.xs,
      children: [
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(l10n.recordDisposalOutcome(results.length), style: Theme.of(context).textTheme.titleMedium),
        ),
        Text(
          l10n.recordDisposalTotals(
            results.whereType<DisposalDone>().length,
            results.whereType<DisposalLeftOut>().length,
            results.whereType<DisposalFailed>().length,
          ),
        ),
        if (untold > 0) Text(l10n.recordDisposalTotalUntold(untold)),
        Text(l10n.recordDisposalNotCovered),
      ],
    );
  }
}
