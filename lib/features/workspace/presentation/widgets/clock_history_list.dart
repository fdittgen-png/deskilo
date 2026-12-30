// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What happened to the date of a test business: who changed it when, and each day with its jobs.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/workspace_clock.dart';
import '../../providers/workspace_clock_providers.dart';
import '../clock_words.dart';

/// The changes and the days of the business of this [clock], newest first, both closed until somebody looks for them.
class ClockHistoryList extends ConsumerWidget {
  const ClockHistoryList(this.clock, {super.key});

  final WorkspaceClock clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, format = ref.watch(appFormatProvider), workspaceId = clock.workspaceId;
    return AsyncReadBody<ClockHistory>.part(
      value: ref.watch(clockHistoryProvider(workspaceId)),
      onRetry: () => ref.invalidate(clockHistoryProvider(workspaceId)),
      data: (history) => Column(
        children: [
          _Part(
            partKey: 'system-date-changes',
            title: l10n.systemDateChanges,
            empty: l10n.systemDateNoChanges,
            rows: [
              for (final change in history.changes)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(switch (change.after) { null => l10n.systemDateRealWord, final at => clockMoment(format, clock, at) }),
                  subtitle: Text(_changed(l10n, clockMoment(format, clock, change.changedAt), change.by)),
                ),
            ],
          ),
          _Part(
            partKey: 'system-date-days',
            title: l10n.systemDateDays,
            empty: l10n.systemDateNoDays,
            rows: [for (final job in history.days) _JobRow(job, format)],
          ),
        ],
      ),
    );
  }
}

/// When the date was changed and [by] whom, as far as the server says it.
String _changed(AppLocalizations l10n, String moment, ClockChanger? by) => switch (by) {
  null => l10n.systemDateWasChanged(moment),
  (name: null) => l10n.systemDateWasChangedByGone(moment),
  (name: final String name) => l10n.systemDateWasChangedBy(moment, name),
};

/// One closed part of the history, or the sentence that says it is empty.
class _Part extends StatelessWidget {
  const _Part({required this.partKey, required this.title, required this.empty, required this.rows});

  final String partKey, title, empty;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: ValueKey(partKey),
    tilePadding: EdgeInsets.zero,
    title: Text(title),
    children: rows.isEmpty ? [Align(alignment: AlignmentDirectional.centerStart, child: Text(empty))] : rows,
  );
}

/// One job of one day with its result.
class _JobRow extends StatelessWidget {
  const _JobRow(this.job, this.format);

  final ClockDayJob job;
  final AppFormat format;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final outcome = switch (job.outcome) {
      ClockOutcome.done => l10n.systemDateDone(job.made ?? 0),
      ClockOutcome.failed => l10n.systemDateFailed,
      ClockOutcome.takenBack => l10n.systemDateTakenBack,
    };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('${clockDay(format, job.day)} · ${clockJobName(l10n, job.job)}'),
      subtitle: Text([outcome, ?job.code, if (!job.counts) l10n.systemDateOlder].join(' · ')),
    );
  }
}
