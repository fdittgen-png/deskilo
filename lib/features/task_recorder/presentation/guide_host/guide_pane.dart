// SPDX-License-Identifier: AGPL-3.0-or-later
// The guide's localized step pane and clickable contents.
part of 'guide_host.dart';

class _Pane extends ConsumerWidget {
  const _Pane({
    required this.session,
    required this.run,
    required this.blocked,
    required this.targetMissing,
    required this.targetTwice,
    required this.recordClosed,
    required this.showSteps,
    required this.onToggleSteps,
    required this.onShowMe,
    required this.onOpenStep,
    required this.canOpenPage,
    required this.onMinimize,
  });

  final GuideSessionState session;
  final GuideRun run;
  final bool blocked;
  final bool targetMissing;

  /// The person sees more than one control of the step's name.
  final bool targetTwice;

  /// The step speaks about a record that is not open.
  final bool recordClosed;
  final bool showSteps;
  final VoidCallback onToggleSteps;
  final VoidCallback? onShowMe;
  final ValueChanged<GuideStep> onOpenStep;
  final bool canOpenPage;
  final VoidCallback onMinimize;

  /// Why the guide waits, and where it goes on.
  String _pausedText(AppLocalizations l10n) => switch (session) {
    GuideSessionState(pauseReason: GuidePauseReason.featureOff) =>
      l10n.guideHostPausedFeature,
    GuideSessionState(
      pauseReason: GuidePauseReason.businessChanged,
      :final business?,
      :final elsewhere,
    ) =>
      elsewhere == null
          ? l10n.guideHostPausedBack(business)
          : l10n.guideHostPausedBusiness(business, elsewhere),
    _ => l10n.guideHostPausedScope,
  };

  List<Widget> _notices(
    BuildContext context,
    GuideStep? step, {
    required bool ended,
    required bool waiting,
  }) {
    final l10n = context.l10n;
    final steps = run.guide.steps;
    final inRecovery = step != null && step.id.contains('r');
    return [
      if (ended)
        _Notice(
          'guide-host-${run.state.name}',
          switch (run) {
            GuideRun(state: GuideRunState.stopped) => l10n.guideHostStopped,
            GuideRun(:final leftOut) when leftOut > 0 =>
              l10n.guideHostGoneThrough(leftOut),
            _ => l10n.guideHostCompleted,
          },
        )
      else if (run.state == GuideRunState.paused)
        _Notice(
          'guide-host-paused-${session.pauseReason?.name ?? 'other'}',
          _pausedText(l10n),
        )
      else if (blocked)
        _Notice('guide-host-blocked', l10n.guideHostBlocked),
      if (!ended && run.state == GuideRunState.running && !blocked) ...[
        if (step != null &&
            guideStepRoute(steps, step) == null &&
            onShowMe != null)
          _Notice(
            'guide-host-no-destination',
            l10n.guideHostDestinationMissing,
          ),
        if (inRecovery) _Notice('guide-host-recovery', l10n.guideHostRecovery),
        if (run.uncertain)
          _Notice('guide-host-uncertain', l10n.guideHostUncertain),
        if (waiting) _Notice('guide-host-waiting', l10n.guideHostWaiting),
        if (!waiting) ?_pointing(l10n, step?.destination),
      ],
    ];
  }

  /// Why nothing on the page is pointed at, or null when something is.
  Widget? _pointing(AppLocalizations l10n, String? page) {
    if (recordClosed && page != null) {
      return _Notice('guide-host-open-record', guideOpenRecordText(l10n, page));
    }
    if (targetTwice) return _Notice('guide-host-twice', l10n.guideHostTwice);
    if (!targetMissing) return null;
    return _Notice('guide-host-not-on-screen', l10n.guideHostNotOnScreen);
  }

  /// The page that the button of [step] opens: its own, or the list to
  /// choose the record from while that is not open.
  String? _entry(List<GuideStep> steps, GuideStep step) {
    final route = guideStepRoute(steps, step);
    return route != null && recordClosed ? pageCatalogue.entryOf(route) : route;
  }

  Widget _header(
    BuildContext context,
    TextTheme text,
    GuideSession notifier, {
    required bool ended,
  }) {
    final l10n = context.l10n;
    final guide = run.guide;
    return Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            guide.title ?? (l10n.guideHostTitle),
            style: text.titleSmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      if (!ended)
        IconButton(
          key: const ValueKey('guide-host-minimize'),
          tooltip: l10n.guideHostMinimize,
          icon: const Icon(Icons.minimize_rounded),
          onPressed: onMinimize,
        ),
      if (ended)
        IconButton(
          key: const ValueKey('guide-host-close'),
          tooltip: l10n.guideHostClose,
          icon: const Icon(Icons.close),
          onPressed: notifier.close,
        )
      else
        IconButton(
          key: const ValueKey('guide-host-stop'),
          tooltip: l10n.guideHostStop,
          icon: const Icon(Icons.stop_circle_outlined),
          onPressed: notifier.stop,
        ),
    ],
  );
  }

  Widget _actionRow(
    BuildContext context,
    GuideSession notifier,
    GuideStep? step, {
    required int mainIndex,
    required bool waiting,
  }) {
    final l10n = context.l10n;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      alignment: WrapAlignment.end,
      children: [
        if (run.state == GuideRunState.paused) ...[
          if (session.canResume)
            FilledButton(
              key: const ValueKey('guide-host-resume'),
              onPressed: notifier.resume,
              child: Text(l10n.guideHostResume),
            ),
        ] else ...[
          TextButton(
            key: const ValueKey('guide-host-back'),
            onPressed: mainIndex > 0 && !waiting
                ? notifier.back
                : null,
            child: Text(l10n.guideHostBack),
          ),
          if (step != null && !waiting)
            TextButton(
              key: const ValueKey('guide-host-skip'),
              onPressed: notifier.skip,
              child: Text(guideSkipLabel(l10n, step)),
            ),
          if (!blocked)
            FilledButton.icon(
              key: const ValueKey('guide-host-show-me'),
              onPressed: onShowMe,
              icon: const Icon(Icons.near_me_outlined),
              label: Text(l10n.guideHostShowMe),
            ),
          if (step != null && step.kind != GuideStepKind.perform)
            FilledButton(
              key: const ValueKey('guide-host-done'),
              onPressed: notifier.acknowledge,
              child: Text(l10n.guideHostDone),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // #3828 -- a guide's steps read in the app's words: fetch them (once), and build again when they are there.
    ref.watch(uiLabelsReadyProvider);
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final notifier = ref.read(guideSessionProvider.notifier);
    final guide = run.guide;
    final steps = guide.steps;
    final step = run.current;
    final mainIndex = step == null
        ? steps.length
        : steps.indexWhere(
            (s) => s.id == step.id || s.recovery.any((r) => r.id == step.id),
          );
    final ended =
        run.state == GuideRunState.completed ||
        run.state == GuideRunState.stopped;
    final waiting =
        step != null && run.statusOf(step.id) == GuideStepStatus.waiting;

    final notices = _notices(context, step, ended: ended, waiting: waiting);

    return Material(
      key: const ValueKey('guide-host'),
      elevation: 6,
      borderRadius: AppRadius.xlAll,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(context, text, notifier, ended: ended),
            Row(
              children: [
                if (!ended)
                  Text(
                    l10n.guideHostStepOf(
                          (mainIndex + 1).clamp(1, steps.length),
                          steps.length,
                        ),
                    key: const ValueKey('guide-host-progress'),
                    style: text.labelMedium,
                  ),
                const Spacer(),
                TextButton.icon(
                  key: const ValueKey('guide-host-steps'),
                  onPressed: onToggleSteps,
                  icon: Icon(showSteps ? Icons.expand_less : Icons.list),
                  label: Text(l10n.guideHostSteps),
                ),
              ],
            ),
            if (step != null && !ended) ...[
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                liveRegion: true,
                child: Text(
                  guideStepText(l10n, step),
                  key: ValueKey('guide-host-step-${step.id}'),
                  style: text.bodyLarge,
                ),
              ),
            ],
            if (step != null &&
                !ended &&
                canOpenPage &&
                _entry(steps, step) != null)
              TextButton.icon(
                key: const ValueKey('guide-host-go-to-page'),
                onPressed: blocked || run.state != GuideRunState.running
                    ? null
                    : () => onOpenStep(step),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text(
                  guideDestinationLabel(l10n, _entry(steps, step)!),
                ),
              ),
            for (final n in notices) ...[
              const SizedBox(height: AppSpacing.xs),
              n,
            ],
            if (!ended) ...[
              const SizedBox(height: AppSpacing.sm),
              LinearProgressIndicator(
                value: steps.isEmpty
                    ? 0
                    : steps
                              .where(
                                (s) =>
                                    run.statusOf(s.id) ==
                                        GuideStepStatus.done ||
                                    run.statusOf(s.id) ==
                                        GuideStepStatus.acknowledged,
                              )
                              .length /
                          steps.length,
              ),
            ],
            if (showSteps)
              _StepList(
                run: run,
                onOpen:
                    run.state == GuideRunState.running && !waiting && !blocked
                    ? onOpenStep
                    : null,
              ),
            if (!ended) ...[
              const SizedBox(height: AppSpacing.sm),
              _actionRow(context, notifier, step, mainIndex: mainIndex, waiting: waiting),
            ],
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.id, this.text);

  final String id;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      key: ValueKey(id),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: AppRadius.mdAll,
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.sm),
        child: Text(text, style: TextStyle(color: scheme.onSecondaryContainer)),
      ),
    );
  }
}

/// Every step and its status, readable by a screen reader.
class _StepList extends StatelessWidget {
  const _StepList({required this.run, this.onOpen});

  final GuideRun run;
  final ValueChanged<GuideStep>? onOpen;

  /// One sign for each state, so none is told from another by words alone.
  static IconData _statusIcon(GuideStepStatus status) => switch (status) {
    GuideStepStatus.pending => Icons.radio_button_unchecked,
    GuideStepStatus.waiting => Icons.hourglass_empty,
    GuideStepStatus.done => Icons.check_circle_outline,
    GuideStepStatus.acknowledged => Icons.task_alt,
    GuideStepStatus.skipped => Icons.remove_circle_outline,
    GuideStepStatus.passed => Icons.fast_forward_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String status(GuideStepStatus s) => switch (s) {
      GuideStepStatus.pending => l10n.guideHostStatusPending,
      GuideStepStatus.waiting => l10n.guideHostStatusWaiting,
      GuideStepStatus.done => l10n.guideHostStatusDone,
      GuideStepStatus.acknowledged => l10n.guideHostStatusAcknowledged,
      GuideStepStatus.skipped => l10n.guideHostStatusSkipped,
      GuideStepStatus.passed => l10n.guideHostStatusPassed,
    };
    final current = run.current?.id;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 240),
      child: ListView(
        key: const ValueKey('guide-host-step-list'),
        shrinkWrap: true,
        children: [
          for (final s in run.guide.steps)
            ListTile(
              key: ValueKey('guide-host-list-${s.id}'),
              dense: true,
              onTap: onOpen == null ? null : () => onOpen!(s),
              leading: CircleAvatar(
                radius: 14,
                child: Text('${run.guide.steps.indexOf(s) + 1}'),
              ),
              subtitle: Text(
                (guideStepRoute(run.guide.steps, s) == null
                        ? null
                        : guideDestinationLabel(
                            l10n,
                            guideStepRoute(run.guide.steps, s)!,
                          )) ??
                    (l10n.guideHostDestinationMissing),
              ),
              selected: s.id == current,
              title: Text(
                guideStepText(l10n, s),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Tooltip(
                message: status(run.statusOf(s.id)),
                // The icon carries the name; said once is enough.
                excludeFromSemantics: true,
                child: Icon(
                  _statusIcon(run.statusOf(s.id)),
                  semanticLabel: status(run.statusOf(s.id)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
