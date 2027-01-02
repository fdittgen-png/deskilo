// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page on which the owner of a test business chooses the date and time it stands on, runs the days in between and goes back to
// real time. Before anything is set it says what will happen; below it stands what happened.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/chosen_date_refusals.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/date_field.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/system_date_commands.dart';
import '../../domain/workspace_clock.dart';
import '../../providers/workspace_clock_providers.dart';
import '../../providers/workspace_providers.dart';
import '../clock_words.dart';
import '../widgets/clock_history_list.dart';

/// How often the time on the page is read again: the clock there shows minutes.
const Duration _clockTick = Duration(minutes: 1);

/// The date of the selected test business, for its owner; or the one of another [business], for the operator of the installation, who
/// came from the list of stuck days and reads its name above the page.
class SystemDateScreen extends ConsumerWidget {
  const SystemDateScreen({this.business, super.key});

  /// Where the address of the page names the business that is visited.
  static const businessParam = 'business';

  final String? business;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, id = business ?? ref.watch(currentWorkspaceProvider).settled?.id;
    return Scaffold(
      appBar: pageBar(context, title: l10n.systemDatePageTitle),
      body: id == null
          ? const LoadingView()
          : AsyncReadBody(
              value: ref.watch(workspaceClockProvider(id)),
              onRetry: () => ref.invalidate(workspaceClockProvider(id)),
              data: (read) => SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (business != null && read != null) _VisitedName(id),
                    switch (read?.clock) {
                      null => Text(l10n.systemDateNone, key: const ValueKey('system-date-none')),
                      WorkspaceClock(mayChange: false) => Text(l10n.systemDateNotOwner, key: const ValueKey('system-date-not-owner')),
                      final clock => _OwnersClock(clock, key: ValueKey(clock.workspaceId)),
                    },
                  ],
                ),
              ),
            ),
    );
  }
}

/// The name of the business the operator visits, so that nobody changes the date of the wrong one.
class _VisitedName extends ConsumerWidget {
  const _VisitedName(this.id);

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(allWorkspacesProvider).settled ?? const []; // empty-ok: the id stands there while no name is read
    final name = all.where((w) => w.id == id).firstOrNull?.name ?? id;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Text(name, key: const ValueKey('system-date-business'), style: Theme.of(context).textTheme.titleLarge),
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

  /// Whether the date runs on; null: as it is now.
  bool? _runs;

  /// The picked time comes twice on that day, and which one is meant.
  bool _twice = false;
  ClockHour? _hour;

  /// When the clock of the business was read, and the redraw of each minute since.
  late DateTime _readAt = ref.read(clockProvider).now();
  Timer? _minute;

  @override
  void initState() {
    super.initState();
    _minute = Timer.periodic(_clockTick, (_) => setState(() {}));
  }

  @override
  void didUpdateWidget(_OwnersClock old) {
    super.didUpdateWidget(old);
    if (!identical(old.clock, widget.clock)) _readAt = ref.read(clockProvider).now();
  }

  @override
  void dispose() {
    _minute?.cancel();
    super.dispose();
  }

  /// [read], an instant told when the clock was read, as it is now.
  DateTime _onward(DateTime read) => read.add(ref.read(clockProvider).now().difference(_readAt));

  WorkspaceClock get _clock => widget.clock;
  DateTime get _wall => _picked ?? _clock.wall(_clock.now);
  SystemDateCommands get _commands => ref.read(systemDateCommandsProvider(_clock.workspaceId).notifier);

  /// Keeps a picked date and time and forgets which of two equal hours was meant.
  void _pick(DateTime? wall) => setState(() {
    _picked = wall == null ? null : DateTime.utc(wall.year, wall.month, wall.day, wall.hour, wall.minute);
    _twice = false;
    _hour = null;
  });

  /// Asks for the time and keeps the day.
  Future<void> _pickTime() async {
    final at = _wall;
    final time = await showAppTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(at));
    if (time != null && mounted) _pick(DateTime.utc(at.year, at.month, at.day, time.hour, time.minute));
  }

  /// How many days lie between the date in force and the picked one.
  int get _daysAhead {
    final now = _clock.wall(_clock.now), at = _wall;
    return DateTime.utc(at.year, at.month, at.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  }

  /// Runs [action] and says a refusal; what was picked stays then.
  Future<bool> _do(String message, Future<void> Function() action) =>
      runGuarded(context, domain: 'workspace', message: message, action: action);

  /// Sets the picked date and runs the days up to it.
  Future<void> _apply() async {
    var twice = false;
    final done = await _do('choosing the date of the business failed', () async {
      try {
        await _commands.choose(_wall, revision: _clock.revision, runs: _runs ?? _clock.runs, hour: _hour);
      } on Object catch (error, st) {
        twice = chosenTimeComesTwice(error);
        Error.throwWithStackTrace(error, st);
      }
    });
    if (!mounted) return;
    if (done) return _pick(null);
    if (twice) setState(() => _twice = true);
  }

  /// Runs the days that wait.
  Future<void> _goOn() => _do('running the days of the business failed', () => _commands.goOn(_clock.daysLeft));

  /// Gives the business real time again.
  Future<void> _reset() async {
    final done = await _do('going back to real time failed', () => _commands.reset(revision: _clock.revision));
    if (done && mounted) _pick(null);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, format = ref.watch(appFormatProvider);
    final way = ref.watch(systemDateCommandsProvider(_clock.workspaceId)), clock = way?.last ?? _clock, busy = way != null;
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
          '${clockMoment(format, clock, busy || (clock.dated && !clock.runs) ? clock.now : _onward(clock.now))} · ${clock.timezone}',
          key: const ValueKey('system-date-now'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(clock.dated ? l10n.systemDateReal(clockMoment(format, clock, _onward(clock.realNow))) : l10n.systemDateIsReal),
        if (clock.dated && !busy)
          TextButton(key: const ValueKey('system-date-reset'), onPressed: _reset, child: Text(l10n.systemDateReset)),
        if (clock.daysLeft > 0 || clock.stopped != null) ..._days(clock, format, way) else ..._choice(format, busy: busy),
        const SizedBox(height: AppSpacing.lg),
        ClockHistoryList(_clock),
      ],
    );
  }

  /// The days on the way: how far they are, stop and go on, and the reason of one that stopped.
  List<Widget> _days(WorkspaceClock clock, AppFormat format, DaysOnTheWay? way) {
    final l10n = context.l10n, stopped = clock.stopped;
    return [
      const SizedBox(height: AppSpacing.md),
      if (way != null) ...[
        LinearProgressIndicator(value: way.total == 0 ? null : ((way.total - clock.daysLeft) / way.total).clamp(0, 1)),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.systemDateProgress('${(way.total - clock.daysLeft).clamp(0, way.total)}', '${way.total}'), key: const ValueKey('system-date-progress')),
        OutlinedButton(
          key: const ValueKey('system-date-stop'),
          onPressed: way.halting ? null : _commands.halt,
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
          if (stoppedDayText(l10n, stopped) case final why?) Text(why, key: const ValueKey('system-date-why')),
          if (stoppedDayCodes(stopped) case final codes?) Text(l10n.systemDateCode(codes)),
        ],
        const SizedBox(height: AppSpacing.sm),
        FilledButton(
          key: const ValueKey('system-date-go-on'),
          onPressed: _goOn,
          child: Text(stopped == null ? l10n.systemDateGoOn : l10n.systemDateTryDay),
        ),
      ],
    ];
  }

  /// The new date with its shortcuts, what setting it does, and the button that sets it.
  List<Widget> _choice(AppFormat format, {required bool busy}) {
    final l10n = context.l10n, at = _wall, refusal = _clock.refusal, days = _daysAhead;
    if (refusal != null) {
      return [const SizedBox(height: AppSpacing.md), Text(clockRefusalText(l10n, refusal), key: const ValueKey('system-date-refused'))];
    }
    return [
      const SizedBox(height: AppSpacing.lg),
      AppDateField(
        key: const ValueKey('system-date-day'),
        label: l10n.systemDateNew,
        value: DateTime(at.year, at.month, at.day),
        enabled: !busy,
        onChanged: (read) {
          if (read.date case final day?) _pick(DateTime.utc(day.year, day.month, day.day, at.hour, at.minute));
        },
      ),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          OutlinedButton.icon(
            key: const ValueKey('system-date-time'),
            onPressed: busy ? null : _pickTime,
            icon: const Icon(Icons.schedule_outlined),
            label: Text(format.wallTime(at)),
          ),
          ActionChip(
            key: const ValueKey('system-date-next-day'),
            label: Text(l10n.systemDateNextDay),
            onPressed: busy ? null : () => _pick(DateTime.utc(at.year, at.month, at.day + 1, at.hour, at.minute)),
          ),
          ActionChip(
            key: const ValueKey('system-date-next-month'),
            label: Text(l10n.systemDateNextMonth),
            onPressed: busy ? null : () => _pick(DateTime.utc(at.year, at.month + 1, 1, at.hour, at.minute)),
          ),
        ],
      ),
      SwitchListTile(
        key: const ValueKey('system-date-runs'),
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.systemDateRunsOn),
        subtitle: Text((_runs ?? _clock.runs) ? l10n.systemDateRunsOnActive : l10n.systemDateRunsOnHint),
        value: _runs ?? _clock.runs,
        onChanged: busy ? null : (on) => setState(() => _runs = on),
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
            ? l10n.systemDateWillDays(days, clockDayJobs(l10n).values.join(', '))
            : l10n.systemDateWillNone,
        key: const ValueKey('system-date-will'),
      ),
      if (days < 0) Text(l10n.systemDateWillBefore, key: const ValueKey('system-date-before')),
      Text(l10n.systemDateWillStay),
      Text(l10n.systemDateWillKeep),
      const SizedBox(height: AppSpacing.md),
      FilledButton(
        key: const ValueKey('system-date-apply'),
        onPressed: busy || (_picked == null && (_runs ?? _clock.runs) == _clock.runs) || (_twice && _hour == null) ? null : _apply,
        child: Text(l10n.systemDateApply),
      ),
    ];
  }
}
