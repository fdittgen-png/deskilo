// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Diagnostics page's fourth tab: the jobs of the installation. Each says in plain words what it does, when it last ran, what
// it did and which records are stuck, those that need somebody first. A database without a scheduler says what does not
// run by itself. The server refuses anyone but its operator; no person is named, and a business only where its chosen date is stuck.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/instance/installation_job_words.dart';
import '../../../../core/instance/instance_jobs.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/page_measure.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/help_row.dart';
import '../../../../core/ui/kit/copy_value.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../workspace/providers/instance_providers.dart';
import 'stuck_businesses.dart';

/// The tab: the jobs as they are read, or why there are none.
class InstanceJobsTab extends ConsumerWidget {
  const InstanceJobsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return SingleChildScrollView(
      padding: AppSpacing.lgAll,
      child: FormColumn(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            HelpRow(
              title: l10n.instanceJobsTab,
              subtitle: Text(l10n.instanceJobsIntro),
              topic: l10n.instanceJobsTab,
              anchor: HelpAnchor.advancedJobs,
            ),
            const SizedBox(height: AppSpacing.lg),
            const StuckBusinesses(),
            AsyncReadBody<InstallationJobs?>.part(
              value: ref.watch(instanceJobsProvider),
              onRetry: () => ref.invalidate(instanceJobsProvider),
              data: (jobs) => jobs == null
                  ? Text(l10n.instanceJobsUnknown, key: const ValueKey('instance-jobs-unknown'))
                  : _Jobs(answer: jobs),
            ),
          ],
        ),
      ),
    );
  }
}

/// The jobs in two parts: those that need somebody, and the others.
class _Jobs extends StatelessWidget {
  const _Jobs({required this.answer});

  final InstallationJobs answer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (answer.jobs.isEmpty) return Text(l10n.instanceJobsNone, key: const ValueKey('instance-jobs-none'));
    final open = [for (final j in answer.jobs) if (j.state.needsSomebody) j];
    final quiet = [for (final j in answer.jobs) if (!j.state.needsSomebody) j];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!answer.scheduler)
          _Notice(
            key: const ValueKey('instance-jobs-no-scheduler'),
            title: l10n.instanceJobsNoScheduler,
            text: l10n.instanceJobsNoSchedulerText,
          )
        else if (answer.historySince == null)
          _Notice(key: const ValueKey('instance-jobs-no-history'), text: l10n.instanceJobsNoHistory),
        if (open.isNotEmpty) ...[
          SectionHeading(l10n.instanceJobsNeedYou),
          for (final job in open) _JobRow(job: job),
          const SizedBox(height: AppSpacing.lg),
        ],
        if (quiet.isNotEmpty) ...[
          SectionHeading(answer.scheduler ? l10n.instanceJobsRunning : l10n.instanceJobsNotRunning),
          for (final job in quiet) _JobRow(job: job),
        ],
      ],
    );
  }
}

/// What holds for the whole list, above it.
class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.title, super.key});

  final String? title;
  final String text;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: AppSpacing.lg),
    child: ListTile(
      leading: const Icon(Icons.info_outline),
      title: Text(title ?? text),
      subtitle: title == null ? null : Text(text),
    ),
  );
}

/// One job: what it does, what stands about it and its times. One with stuck records opens to their list.
class _JobRow extends StatelessWidget {
  const _JobRow({required this.job});

  final InstallationJob job;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final key = ValueKey('instance-job-${job.name}');
    final leading = Icon(_icon(job.state), color: job.state.needsSomebody ? Theme.of(context).colorScheme.error : null);
    final title = Text(installationJobTitle(l10n, job.name));
    final lines = _lines(context);
    final subtitle = lines.isEmpty
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [for (final line in lines) Text(line)],
          );
    if (job.records.isEmpty) {
      return ListTile(key: key, contentPadding: EdgeInsets.zero, leading: leading, title: title, subtitle: subtitle);
    }
    return ExpansionTile(
      key: key,
      tilePadding: EdgeInsets.zero,
      leading: leading,
      title: title,
      subtitle: subtitle,
      children: [
        for (final record in job.records) _RecordRow(record: record),
        if (job.stuck > job.records.length)
          Padding(padding: AppSpacing.smAll, child: Text(l10n.instanceJobStuckMore(job.records.length))),
      ],
    );
  }

  /// What stands about the job, then its times and what it did; what is not known is left out.
  List<String> _lines(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return [
      ?switch (job.state) {
        JobState.failed => l10n.instanceJobFailed(
          job.failedAt == null ? '—' : format.dateTime(job.failedAt!),
          jobReasonText(l10n, job.failedReason ?? ''),
        ),
        JobState.late => l10n.instanceJobLate,
        JobState.missing => l10n.instanceJobMissing,
        JobState.off => l10n.instanceJobOff,
        JobState.notSetUp => l10n.instanceJobNotSetUp,
        JobState.neverRan => l10n.instanceJobNeverRan,
        JobState.noScheduler => job.byApp ? l10n.instanceJobByApp : l10n.instanceJobNotDone,
        JobState.stuck || JobState.fine || JobState.unknown => null,
      },
      if (job.stuckSince case final since? when job.stuck > 0) l10n.instanceJobStuck(job.stuck, format.dateTime(since)),
      if (job.serviceFailedAt case final failed?) ...[
        l10n.instanceJobServiceFailed(format.dateTime(failed)),
        if (job.serviceNumber case final number?) l10n.instanceJobServiceNumber(number),
      ],
      if (job.lastRun case final run?) l10n.instanceJobLastRun(format.dateTime(run)),
      if (job.lastSuccess case final success? when success != job.lastRun) l10n.instanceJobLastSuccess(format.dateTime(success)),
      if (job.doneSince case final since? when (job.done ?? 0) > 0) l10n.instanceJobDone(job.done!, format.dateTime(since)),
      if (job.found > 0) l10n.instanceJobFound(job.found),
    ];
  }

  static IconData _icon(JobState state) => switch (state) {
    JobState.failed => Icons.error_outline,
    JobState.late => Icons.running_with_errors_outlined,
    JobState.stuck => Icons.warning_amber_outlined,
    JobState.missing => Icons.event_busy_outlined,
    JobState.off || JobState.noScheduler => Icons.pause_circle_outline,
    JobState.notSetUp => Icons.settings_outlined,
    JobState.neverRan || JobState.unknown => Icons.hourglass_empty_outlined,
    JobState.fine => Icons.check_circle_outline,
  };
}

/// One stuck record: its kind and the reason in words, since when, and its id to copy, which finds it in the database.
class _RecordRow extends StatelessWidget {
  const _RecordRow({required this.record});

  final StuckRecord record;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      key: ValueKey('instance-job-record-${record.id}'),
      contentPadding: const EdgeInsetsDirectional.only(start: AppSpacing.md),
      title: Text(stuckRecordKind(l10n, record.kind)),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(jobReasonText(l10n, record.reason)),
          Text(l10n.instanceJobStuckSince(appFormatOf(context).dateTime(record.since))),
          SelectableText(record.id),
        ],
      ),
      trailing: CopyValueButton(value: record.id),
    );
  }
}
