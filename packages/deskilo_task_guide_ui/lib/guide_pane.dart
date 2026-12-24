// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The guide's pane: the step, what stands in its way, what the reader may do,
// and the list of all steps. It decides nothing: every button tells the host.

import 'package:deskilo_task_recording/guide_run.dart';
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/material.dart';

import 'guide_words.dart';
import 'src/guide_sizes.dart';

/// The pane that shows [run] and offers what the reader may do now.
class GuidePane extends StatelessWidget {
  /// A pane for [run] in the host's [words].
  const GuidePane({
    required this.run,
    required this.words,
    required this.pageOf,
    required this.entry,
    required this.pausedFor,
    required this.canResume,
    required this.blocked,
    required this.targetMissing,
    required this.targetTwice,
    required this.recordClosed,
    required this.showSteps,
    required this.onToggleSteps,
    required this.onShowMe,
    required this.onOpenStep,
    required this.onMinimize,
    required this.onBack,
    required this.onSkip,
    required this.onDone,
    required this.onResume,
    required this.onStop,
    required this.onClose,
    super.key,
  });

  /// The reader's way through the guide so far.
  final GuideRun run;

  /// Every sentence of the pane.
  final GuideWords words;

  /// The page a step is on; null when nothing says so.
  final String? Function(GuideStep step) pageOf;

  /// The page the current step's button opens: its own, or the list to choose
  /// a record from. Null where there is nothing to open; no button then.
  final String? entry;

  /// The host's name for the reason of a pause, for the key of its notice.
  final String? pausedFor;

  /// Whether a paused guide can go on here.
  final bool canResume;

  /// Something else on the screen has to be answered first.
  final bool blocked;

  /// The control of the step is not on the page.
  final bool targetMissing;

  /// The reader sees more than one control of the step's name.
  final bool targetTwice;

  /// The step speaks about a record that is not open.
  final bool recordClosed;

  /// Whether the list of all steps is open.
  final bool showSteps;

  /// Opens or closes the list of all steps.
  final VoidCallback onToggleSteps;

  /// Points at the control of the step; null when there is no step.
  final VoidCallback? onShowMe;

  /// Goes to a step and opens its page.
  final ValueChanged<GuideStep> onOpenStep;

  /// Folds the pane into the circle.
  final VoidCallback onMinimize;

  /// Goes to the step before.
  final VoidCallback onBack;

  /// Goes on without the step.
  final VoidCallback onSkip;

  /// Says that a step nobody can check is done.
  final VoidCallback onDone;

  /// Goes on after a pause.
  final VoidCallback onResume;

  /// Ends the guide before its last step.
  final VoidCallback onStop;

  /// Puts an ended guide away.
  final VoidCallback onClose;

  /// What the reader has to know about the guide or the step now.
  List<Widget> _notices(
    GuideStep? step, {
    required bool ended,
    required bool waiting,
  }) {
    final inRecovery = step?.isAdvice ?? false;
    return [
      if (ended)
        _Notice(
          'guide-host-${run.state.name}',
          switch (run) {
            GuideRun(state: GuideRunState.stopped) => words.stopped,
            GuideRun(:final leftOut) when leftOut > 0 =>
              words.goneThrough(leftOut),
            _ => words.completed,
          },
        )
      else if (run.state == GuideRunState.paused)
        _Notice(
          'guide-host-paused-${pausedFor ?? 'other'}',
          words.paused,
        )
      else if (blocked)
        _Notice('guide-host-blocked', words.blocked),
      if (!ended && run.state == GuideRunState.running && !blocked) ...[
        if (step != null && pageOf(step) == null && onShowMe != null)
          _Notice('guide-host-no-destination', words.noDestination),
        if (inRecovery) _Notice('guide-host-recovery', words.recovery),
        if (run.uncertain)
          _Notice('guide-host-uncertain', words.uncertain),
        if (waiting) _Notice('guide-host-waiting', words.waiting),
        if (!waiting) ?_pointing(step?.destination),
      ],
    ];
  }

  /// Why nothing on the page is pointed at, or null when something is.
  Widget? _pointing(String? page) {
    if (recordClosed && page != null) {
      return _Notice('guide-host-open-record', words.openRecord(page));
    }
    if (targetTwice) return _Notice('guide-host-twice', words.severalControls);
    if (!targetMissing) return null;
    return _Notice('guide-host-not-on-screen', words.notOnScreen);
  }

  /// The title of the guide, and what puts it away.
  Widget _header(TextTheme text, {required bool ended}) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            run.guide.title ?? words.untitled,
            style: text.titleSmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      if (!ended)
        IconButton(
          key: const ValueKey('guide-host-minimize'),
          tooltip: words.minimize,
          icon: const Icon(Icons.minimize_rounded),
          onPressed: onMinimize,
        ),
      if (ended)
        IconButton(
          key: const ValueKey('guide-host-close'),
          tooltip: words.close,
          icon: const Icon(Icons.close),
          onPressed: onClose,
        )
      else
        IconButton(
          key: const ValueKey('guide-host-stop'),
          tooltip: words.stop,
          icon: const Icon(Icons.stop_circle_outlined),
          onPressed: onStop,
        ),
    ],
  );

  /// The buttons for the step, or for the pause.
  Widget _actionRow(
    GuideStep? step, {
    required int mainIndex,
    required bool waiting,
  }) {
    return Wrap(
      spacing: GuideSizes.gap,
      runSpacing: GuideSizes.tight,
      alignment: WrapAlignment.end,
      children: [
        if (run.state == GuideRunState.paused) ...[
          if (canResume)
            FilledButton(
              key: const ValueKey('guide-host-resume'),
              onPressed: onResume,
              child: Text(words.resume),
            ),
        ] else ...[
          TextButton(
            key: const ValueKey('guide-host-back'),
            onPressed: mainIndex > 0 && !waiting ? onBack : null,
            child: Text(words.back),
          ),
          if (step != null && !waiting)
            TextButton(
              key: const ValueKey('guide-host-skip'),
              onPressed: onSkip,
              child: Text(words.skip(step)),
            ),
          if (!blocked)
            FilledButton.icon(
              key: const ValueKey('guide-host-show-me'),
              onPressed: onShowMe,
              icon: const Icon(Icons.near_me_outlined),
              label: Text(words.showMe),
            ),
          if (step != null && step.kind != GuideStepKind.perform)
            FilledButton(
              key: const ValueKey('guide-host-done'),
              onPressed: onDone,
              child: Text(words.done),
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final steps = run.guide.steps;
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

    final notices = _notices(step, ended: ended, waiting: waiting);

    return Material(
      key: const ValueKey('guide-host'),
      elevation: 6,
      borderRadius: GuideSizes.paneCorners,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(GuideSizes.inset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(text, ended: ended),
            Row(
              children: [
                if (!ended)
                  Text(
                    words.stepOf(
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
                  label: Text(words.allSteps),
                ),
              ],
            ),
            if (step != null && !ended) ...[
              const SizedBox(height: GuideSizes.gap),
              Semantics(
                liveRegion: true,
                child: Text(
                  words.step(step),
                  key: ValueKey('guide-host-step-${step.id}'),
                  style: text.bodyLarge,
                ),
              ),
            ],
            if (entry case final page? when step != null && !ended)
              TextButton.icon(
                key: const ValueKey('guide-host-go-to-page'),
                onPressed: blocked || run.state != GuideRunState.running
                    ? null
                    : () => onOpenStep(step),
                icon: const Icon(Icons.open_in_new, size: 16),
                label: Text(words.page(page)),
              ),
            for (final n in notices) ...[
              const SizedBox(height: GuideSizes.tight),
              n,
            ],
            if (!ended) ...[
              const SizedBox(height: GuideSizes.gap),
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
                words: words,
                pageOf: pageOf,
                onOpen:
                    run.state == GuideRunState.running && !waiting && !blocked
                    ? onOpenStep
                    : null,
              ),
            if (!ended) ...[
              const SizedBox(height: GuideSizes.gap),
              _actionRow(step, mainIndex: mainIndex, waiting: waiting),
            ],
          ],
        ),
      ),
    );
  }
}

/// One sentence the reader has to know, set apart from the step.
class _Notice extends StatelessWidget {
  const _Notice(this.id, this.text);

  /// The key it is found by.
  final String id;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      key: ValueKey(id),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer,
        borderRadius: GuideSizes.noticeCorners,
      ),
      child: Padding(
        padding: const EdgeInsets.all(GuideSizes.gap),
        child: Text(text, style: TextStyle(color: scheme.onSecondaryContainer)),
      ),
    );
  }
}

/// Every step and its status, readable by a screen reader.
class _StepList extends StatelessWidget {
  const _StepList({
    required this.run,
    required this.words,
    required this.pageOf,
    this.onOpen,
  });

  final GuideRun run;
  final GuideWords words;
  final String? Function(GuideStep step) pageOf;

  /// Goes to a step; null while the guide cannot go anywhere.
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
                switch (pageOf(s)) {
                  final page? => words.page(page),
                  null => words.noDestination,
                },
              ),
              selected: s.id == current,
              title: Text(
                words.step(s),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Tooltip(
                message: words.status(run.statusOf(s.id)),
                // The icon carries the name; said once is enough.
                excludeFromSemantics: true,
                child: Icon(
                  _statusIcon(run.statusOf(s.id)),
                  semanticLabel: words.status(run.statusOf(s.id)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
