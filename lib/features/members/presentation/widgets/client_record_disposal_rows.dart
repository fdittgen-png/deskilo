// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One client record on the disposal page: whose it is, of what kind, under which policy, and what stands to be done or
// was done with it. No purpose and no note: neither is in the preview.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/business_day.dart';
import '../../domain/client_record.dart';
import '../../domain/client_record_disposal.dart';
import 'client_record_disposal_words.dart';

/// The facts of [record] in lines under the client's name, and under them [lines] of their own.
class _RecordFacts extends ConsumerWidget {
  const _RecordFacts({required this.record, required this.timezone, required this.lines});

  final DisposalRecord record;

  /// The business's time zone: the day of creation is the one of its clock.
  final String? timezone;
  final List<Widget> lines;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final created = appFormatOf(context).dates(DateShape.date).format(businessDateOf(record.createdAt, timezone));
    final version = record.policyVersion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          disposalClientName(l10n, record, filmed: ref.watch(recordingPrivacyProvider)),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        Text(disposalKindText(l10n, record, created)),
        if (record.state == ClientRecordState.archived) Text(l10n.clientRecordArchived),
        if (record.policyName.isNotEmpty && version != null) Text(l10n.recordDisposalPolicy(record.policyName, version)),
        ...lines,
      ],
    );
  }
}

/// A record that is due, with its tick where it can be chosen.
class DueRecordRow extends StatelessWidget {
  const DueRecordRow({super.key, required this.due, required this.today, required this.timezone, this.chosen, this.onChosen});

  final DueRecord due;

  /// Today in the business's clock: a day after it is still to come.
  final DateTime today;
  final String? timezone;

  /// Whether it is chosen; null where nothing can be chosen at all, which leaves out the tick.
  final bool? chosen;

  /// Takes the choice; null while it cannot be chosen.
  final ValueChanged<bool>? onChosen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final day = appFormatOf(context).dates(DateShape.date).format(due.dueOn);
    final choose = due.choosable ? onChosen : null;
    final facts = _RecordFacts(
      record: due.record,
      timezone: timezone,
      lines: [
        if (due.cause == DisposalCause.membershipErasure) Text(l10n.recordDisposalErasedMember),
        Text(disposalWillText(l10n, due), style: Theme.of(context).textTheme.labelLarge),
        Text(due.dueOn.isAfter(today) ? l10n.recordDisposalDueFrom(day) : l10n.recordDisposalDueSince(day)),
        if (due.record.held)
          Row(
            spacing: AppSpacing.xs,
            children: [
              const ExcludeSemantics(child: Icon(Icons.lock_outline, size: 18)),
              Expanded(child: Text(l10n.recordDisposalHeld)),
            ],
          ),
      ],
    );
    return MergeSemantics(
      child: InkWell(
        key: ValueKey('record-disposal-row-${due.record.recordId}'),
        onTap: choose == null ? null : () => choose(!(chosen ?? false)),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (chosen case final ticked?)
                Checkbox(
                  key: ValueKey('record-disposal-tick-${due.record.recordId}'),
                  value: ticked,
                  onChanged: choose == null ? null : (on) => choose(on ?? false),
                ),
              Expanded(child: facts),
            ],
          ),
        ),
      ),
    );
  }
}

/// A record a person has to look at, with the reason.
class ReviewRecordRow extends StatelessWidget {
  const ReviewRecordRow({super.key, required this.review, required this.timezone});

  final ReviewRecord review;
  final String? timezone;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: MergeSemantics(
        child: _RecordFacts(
          record: review.record,
          timezone: timezone,
          lines: [
            Text(disposalReviewText(l10n, review.reason), style: Theme.of(context).textTheme.labelLarge),
            if (review.record.held) Text(l10n.recordDisposalHeld),
          ],
        ),
      ),
    );
  }
}

/// A record that was chosen, with [said] of what became of it.
class DisposedRecordRow extends StatelessWidget {
  const DisposedRecordRow({super.key, required this.record, required this.timezone, required this.said});

  final DisposalRecord record;
  final String? timezone;
  final String said;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: MergeSemantics(
      child: _RecordFacts(
        record: record,
        timezone: timezone,
        lines: [Text(said, style: Theme.of(context).textTheme.labelLarge)],
      ),
    ),
  );
}
