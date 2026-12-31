// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The businesses that moved away, on the operator's Diagnostics page below those at rest: the size of the old records, how far the question
// or the deletion is, and what holds it up. The operator can let the question come now; only the owner of the business answers it, so there
// is no button that deletes.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/operator_old_records.dart';
import '../../providers/operator_old_records_providers.dart';
import 'second_factor_sheet.dart';

/// What holds a deletion up, in words, with the names the operator passes on.
@visibleForTesting
String oldRecordsTroubleText(AppLocalizations l10n, OldRecordsTrouble trouble) => switch (trouble.kind) {
  OldRecordsTroubleKind.tables ||
  OldRecordsTroubleKind.secrets ||
  OldRecordsTroubleKind.buckets ||
  OldRecordsTroubleKind.keys => l10n.operatorRecordsUndecided(trouble.what),
  OldRecordsTroubleKind.file => l10n.operatorRecordsFileLeft,
  OldRecordsTroubleKind.busy || OldRecordsTroubleKind.wait => l10n.operatorRecordsBusy,
  OldRecordsTroubleKind.back => l10n.operatorRecordsBack,
  OldRecordsTroubleKind.error => l10n.operatorRecordsStopped(trouble.what),
};

/// The list of the businesses that moved away. Nothing on a server that does not know it.
class OldRecordsSection extends ConsumerWidget {
  const OldRecordsSection({super.key});

  /// Asks for the second factor and lets the question come now.
  Future<void> _ask(BuildContext context, WidgetRef ref, OperatorOldRecords business) async {
    final l10n = context.l10n;
    if (!await SecondFactorSheet.ask(context, ref) || !context.mounted) return;
    final problem = await guardSave(
      domain: 'instance',
      message: 'owner not asked about old records',
      action: () => ref.read(askOldRecordsProvider)(business.id),
      problem: (error) => knownRefusalText(l10n, error) ?? l10n.operatorRecordsNotAsked,
    );
    if (!context.mounted) return;
    if (problem != null) return AppSnack.error(context, problem);
    AppSnack.success(context, l10n.operatorRecordsAskedNow(business.name));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return AsyncReadBody<List<OperatorOldRecords>?>.part(
      value: ref.watch(operatorOldRecordsProvider),
      onRetry: ref.read(readOldRecordsAgainProvider),
      retryKey: const ValueKey('operator-records-retry'),
      refusal: (error) => knownRefusalText(l10n, error),
      data: (moved) => moved == null
          ? const SizedBox.shrink()
          : Column(
              key: const ValueKey('operator-records'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppSpacing.lg),
                SectionHeading(l10n.operatorRecordsTitle),
                Text(l10n.operatorRecordsText),
                const SizedBox(height: AppSpacing.sm),
                if (moved.isEmpty) Text(l10n.operatorRecordsEmpty, key: const ValueKey('operator-records-empty')),
                for (final business in moved) _Moved(business, now: ref.watch(realClockProvider).now(), onAsk: () => _ask(context, ref, business)),
              ],
            ),
    );
  }
}

/// One business that moved away: where it is, its size, how far it is, what holds it up, and the way to let the question come now.
class _Moved extends StatelessWidget {
  const _Moved(this.business, {required this.now, required this.onAsk});

  final OperatorOldRecords business;
  final DateTime now;
  final VoidCallback onAsk;

  /// How far it is, in one sentence.
  String _stage(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return switch (business.stageAt(now)) {
      OldRecordsStage.waits => l10n.operatorRecordsWaits(format.date(business.asksAt)),
      OldRecordsStage.asked => l10n.operatorRecordsAsked(format.date(business.asksAt)),
      OldRecordsStage.agreed => l10n.operatorRecordsAgreed(format.date(business.goesAt!)),
      OldRecordsStage.records => l10n.operatorRecordsRuns(business.rowsGone, format.number(business.rowsGone)),
      OldRecordsStage.files => l10n.operatorRecordsFiles(business.rowsGone, format.number(business.rowsGone)),
      OldRecordsStage.done => l10n.operatorRecordsDone(format.date(business.doneAt!)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return Padding(
      key: ValueKey('operator-records-${business.id}'),
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(business.name, style: Theme.of(context).textTheme.titleMedium),
          Text(l10n.operatorRecordsMoved(business.livesAt, format.date(business.movedAt))),
          if ((business.rows, business.files) case (final rows?, final files?))
            Text(l10n.operatorRecordsSize(rows, format.number(rows), files, format.number(files))),
          Text(_stage(context)),
          if (business.backAtRest case final atRest?)
            InlineBanner(
              key: ValueKey('operator-records-back-${business.id}'),
              icon: Icons.settings_backup_restore,
              text: atRest
                  ? l10n.instanceDoctorMovedBackDetail(business.name, business.livesAt)
                  : l10n.instanceDoctorMovedBackOpenDetail(business.name, business.livesAt),
            ),
          if (business.trouble case final trouble?)
            InlineBanner(
              key: ValueKey('operator-records-trouble-${business.id}'),
              icon: Icons.warning_amber_outlined,
              text: oldRecordsTroubleText(l10n, trouble),
            ),
          if (business.stageAt(now) == OldRecordsStage.waits)
            TextButton(
              key: ValueKey('operator-records-ask-${business.id}'),
              onPressed: onAsk,
              child: Text(l10n.operatorRecordsAsk),
            ),
        ],
      ),
    );
  }
}
