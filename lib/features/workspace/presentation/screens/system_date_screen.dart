// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page on which the owner of a test business chooses the date and time it stands on, runs the days in between and goes back to
// real time. Before anything is set it says what will happen; below it stands what happened.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/server_error.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_date_picker.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/workspace_clock.dart';
import '../../providers/workspace_clock_providers.dart';
import '../../providers/workspace_providers.dart';
import '../clock_words.dart';
import '../widgets/clock_history_list.dart';

/// The date of the selected test business, for its owner.
class SystemDateScreen extends ConsumerWidget {
  const SystemDateScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, workspace = ref.watch(currentWorkspaceProvider).settled;
    return Scaffold(
      appBar: pageBar(context, title: l10n.systemDatePageTitle),
      body: workspace == null
          ? const LoadingView()
          : AsyncReadBody(
              value: ref.watch(workspaceClockProvider(workspace.id)),
              onRetry: () => ref.invalidate(workspaceClockProvider(workspace.id)),
              data: (read) => SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: switch (read?.clock) {
                  null => Text(l10n.systemDateNone, key: const ValueKey('system-date-none')),
                  WorkspaceClock(mayChange: false) => Text(l10n.systemDateNotOwner, key: const ValueKey('system-date-not-owner')),
                  final clock => _OwnersClock(clock, key: ValueKey(clock.workspaceId)),
                },
              ),
            ),
    );
  }
}

/// What the owner reads and does.
class _OwnersClock extends ConsumerStatefulWidget {
  const _OwnersClock(this.clock, {super.key});

  final WorkspaceClock clock;

  @override
  ConsumerState<_OwnersClock> createState() => _OwnersClockState();
}

class _OwnersClockState extends ConsumerState<_OwnersClock> {
  /// The local date and time picked and not set yet; null: the one in force.
  DateTime? _picked;
  bool _runs = false, _busy = false, _halt = false, _twice = false;
  ClockHour? _hour;

  /// The answer of the last day while days are run, and how many there were at the start.
  WorkspaceClock? _running;
  int _total = 0;

  WorkspaceClock get _clock => _running ?? widget.clock;
  String get _id => widget.clock.workspaceId;
  DateTime get _wall => _picked ?? WorkspaceTime.wall(widget.clock.now);

  @override
  void initState() {
    super.initState();
    _runs = widget.clock.runs;
  }

  /// Keeps a picked date and time and forgets which of two equal hours was meant.
  void _pick(DateTime wall) => setState(() {
    _picked = DateTime.utc(wall.year, wall.month, wall.day, wall.hour, wall.minute);
    _twice = false;
    _hour = null;
  });

  /// Asks for the day and keeps the time.
  Future<void> _pickDay() async {
    final at = _wall;
    final day = await showAppDatePicker(
      context: context,
      initialDate: DateTime(at.year, at.month, at.day),
      firstDate: DateTime(at.year - 10),
      lastDate: DateTime(at.year + 10, 12, 31),
    );
    if (day != null && mounted) _pick(DateTime.utc(day.year, day.month, day.day, at.hour, at.minute));
  }

  /// Asks for the time and keeps the day.
  Future<void> _pickTime() async {
    final at = _wall;
    final time = await showAppTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(at));
    if (time != null && mounted) _pick(DateTime.utc(at.year, at.month, at.day, time.hour, time.minute));
  }

  /// How many days lie between the date in force and the picked one.
  int get _daysAhead {
    final now = WorkspaceTime.wall(widget.clock.now), at = _wall;
    return DateTime.utc(at.year, at.month, at.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  }

  /// Runs [action] with the page held, then reads the clock again whatever came of it.
  Future<bool> _held(String message, Future<void> Function() action) async {
    setState(() => _busy = true);
    final done = await runGuarded(context, domain: 'workspace', message: message, action: action);
    if (!mounted) return done;
    try {
      final read = await ref.refresh(workspaceClockProvider(_id).future);
      if (read != null && mounted) ref.read(seenClockRevisionProvider(_id).notifier).saw(read.clock.revision);
    } on Object {
      // trace-exempt: the page shows the failed read itself, with its way to try again
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _running = null;
      });
    }
    return done;
  }

  /// Sets the picked date, then runs the days up to it.
  Future<void> _apply() async {
    final repository = ref.read(workspaceClockRepositoryProvider);
    var days = 0;
    final done = await _held('choosing the date of the business failed', () async {
      try {
        final answer = await repository.choose(_id, _wall, revision: widget.clock.revision, runs: _runs, hour: _hour);
        days = answer.daysLeft;
      } on Object catch (error) {
        if ((serverErrorDetails(error) ?? '').contains('"twice"')) _twice = true;
        rethrow;
      }
    });
    if (!done || !mounted) return;
    setState(() => _picked = null);
    if (days > 0) await _runDays(days);
  }

  /// Runs the days that wait, one call for each, until none is left, one stops or the owner says stop.
  Future<void> _runDays(int days) async {
    final repository = ref.read(workspaceClockRepositoryProvider);
    _halt = false;
    _total = days;
    await _held('running the days of the business failed', () async {
      var left = _total;
      while (mounted && !_halt) {
        final now = await repository.runDay(_id);
        if (mounted) setState(() => _running = now);
        if (now.stopped != null || now.daysLeft == 0 || now.daysLeft >= left) return;
        left = now.daysLeft;
      }
    });
  }

  /// Gives the business real time again.
  Future<void> _reset() async {
    final repository = ref.read(workspaceClockRepositoryProvider);
    if (await _held('going back to real time failed', () => repository.reset(_id, revision: widget.clock.revision)) && mounted) setState(() => _picked = null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, format = ref.watch(appFormatProvider), clock = _clock;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(l10n.systemDateIntro)),
            HelpDot(l10n.systemDatePageTitle, anchor: HelpAnchor.workspaceClock),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        SectionHeading(l10n.systemDateInForce),
        Text(
          '${clockMoment(format, clock.now)} · ${clock.timezone}',
          key: const ValueKey('system-date-now'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(clock.dated ? l10n.systemDateReal(clockMoment(format, clock.realNow)) : l10n.systemDateIsReal),
        if (clock.dated && !_busy)
          TextButton(key: const ValueKey('system-date-reset'), onPressed: _reset, child: Text(l10n.systemDateReset)),
        if (clock.daysLeft > 0 || clock.stopped != null) ..._days(clock, format) else ..._choice(format),
        const SizedBox(height: AppSpacing.lg),
        ClockHistoryList(_id),
      ],
    );
  }

  /// The days on the way: how far they are, stop and go on, and the reason of one that stopped.
  List<Widget> _days(WorkspaceClock clock, AppFormat format) {
    final l10n = context.l10n, stopped = clock.stopped, done = _total - clock.daysLeft;
    return [
      const SizedBox(height: AppSpacing.md),
      if (_running != null || _busy) ...[
        LinearProgressIndicator(value: _total == 0 ? null : (done / _total).clamp(0, 1)),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.systemDateProgress(done.clamp(0, _total), _total), key: const ValueKey('system-date-progress')),
        OutlinedButton(
          key: const ValueKey('system-date-stop'),
          onPressed: _halt ? null : () => setState(() => _halt = true),
          child: Text(l10n.systemDateStop),
        ),
      ] else ...[
        if (stopped == null)
          Text(l10n.systemDateWaiting(clock.daysLeft), key: const ValueKey('system-date-waiting'))
        else ...[
          Text(
            l10n.systemDateStopped(clockDay(format, stopped.day), clockJobName(l10n, stopped.job)),
            key: const ValueKey('system-date-stopped'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          if (stopped.code case final code?) Text(l10n.systemDateCode(code)),
        ],
        const SizedBox(height: AppSpacing.sm),
        FilledButton(
          key: const ValueKey('system-date-go-on'),
          onPressed: () => _runDays(clock.daysLeft),
          child: Text(stopped == null ? l10n.systemDateGoOn : l10n.systemDateTryDay),
        ),
      ],
    ];
  }

  /// The new date with its shortcuts, what setting it does, and the button that sets it.
  List<Widget> _choice(AppFormat format) {
    final l10n = context.l10n, at = _wall, refusal = widget.clock.refusal, days = _daysAhead;
    if (refusal != null) {
      return [const SizedBox(height: AppSpacing.md), Text(clockRefusalText(l10n, refusal), key: const ValueKey('system-date-refused'))];
    }
    return [
      const SizedBox(height: AppSpacing.lg),
      SectionHeading(l10n.systemDateNew),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('system-date-day'),
            onPressed: _busy ? null : _pickDay,
            icon: const Icon(Icons.event_outlined),
            label: Text(format.dates(DateShape.date).format(at)),
          ),
          OutlinedButton.icon(
            key: const ValueKey('system-date-time'),
            onPressed: _busy ? null : _pickTime,
            icon: const Icon(Icons.schedule_outlined),
            label: Text(format.wallTime(at)),
          ),
          ActionChip(
            key: const ValueKey('system-date-next-day'),
            label: Text(l10n.systemDateNextDay),
            onPressed: _busy ? null : () => _pick(DateTime.utc(at.year, at.month, at.day + 1, at.hour, at.minute)),
          ),
          ActionChip(
            key: const ValueKey('system-date-next-month'),
            label: Text(l10n.systemDateNextMonth),
            onPressed: _busy ? null : () => _pick(DateTime.utc(at.year, at.month + 1, 1, at.hour, at.minute)),
          ),
        ],
      ),
      SwitchListTile(
        key: const ValueKey('system-date-runs'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.systemDateRunsOn),
        subtitle: Text(l10n.systemDateRunsOnHint),
        value: _runs,
        onChanged: _busy ? null : (on) => setState(() => _runs = on),
      ),
      if (_twice)
        SegmentedButton<ClockHour>(
          key: const ValueKey('system-date-hour'),
          emptySelectionAllowed: true,
          segments: [
            ButtonSegment(value: ClockHour.first, label: Text(l10n.systemDateFirstHour)),
            ButtonSegment(value: ClockHour.second, label: Text(l10n.systemDateSecondHour)),
          ],
          selected: {?_hour},
          onSelectionChanged: (hour) => setState(() => _hour = hour.firstOrNull),
        ),
      const SizedBox(height: AppSpacing.md),
      SectionHeading(l10n.systemDateWill),
      Text(
        days > 0
            ? l10n.systemDateWillDays(days, clockDayJobs.map((j) => clockJobName(l10n, j)).join(', '))
            : l10n.systemDateWillNone,
        key: const ValueKey('system-date-will'),
      ),
      Text(l10n.systemDateWillStay),
      Text(l10n.systemDateWillKeep),
      const SizedBox(height: AppSpacing.md),
      FilledButton(
        key: const ValueKey('system-date-apply'),
        onPressed: _busy || (_picked == null && _runs == widget.clock.runs) || (_twice && _hour == null) ? null : _apply,
        child: Text(l10n.systemDateApply),
      ),
    ];
  }
}
