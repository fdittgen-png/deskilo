// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The timer on the page Time: the one that runs, and the times that ended and are not saved yet. It is kept on the device,
// so it is there without a connection; only saving asks the server.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/inline_banner.dart';
import '../../../core/ui/kit/status_chip.dart';
import '../application/time_draft_keeper.dart';
import '../domain/member_time.dart';
import '../domain/project_dates.dart';
import '../domain/time_draft.dart';
import '../providers/member_time_providers.dart';
import '../providers/time_draft_providers.dart';
import 'member_time_form.dart';
import 'member_time_rate.dart';
import 'member_time_words.dart';
import 'member_timer_changes.dart';
import 'project_time_words.dart';
import 'project_words.dart';

/// The part "Timer" of the page. [book] is null while the person's projects could not be read.
class MemberTimerPart extends ConsumerStatefulWidget {
  const MemberTimerPart({super.key, required this.workspaceId, required this.book, required this.offline});

  final String workspaceId;
  final MemberTimeBook? book;

  /// Whether the projects could not be read: nothing is saved until they are.
  final bool offline;

  @override
  ConsumerState<MemberTimerPart> createState() => _MemberTimerPartState();
}

class _MemberTimerPartState extends ConsumerState<MemberTimerPart> {
  late final AppLifecycleListener _app;

  @override
  void initState() {
    super.initState();
    // another window may have changed it while this one was not looked at
    _app = AppLifecycleListener(onShow: () => ref.read(timeDraftsProvider(widget.workspaceId).notifier).readAgain());
  }

  @override
  void dispose() {
    _app.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, timer = ref.watch(timeDraftsProvider(widget.workspaceId));
    if (timer.error case final error? when !timer.isLoading) {
      return _Unread(workspaceId: widget.workspaceId, error: error);
    }
    final drafts = timer.value?.drafts;
    if (drafts == null || drafts.running == null && drafts.unsaved.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('member-timer'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Semantics(
            header: true,
            child: Text(l10n.memberTimerTitle, style: Theme.of(context).textTheme.titleMedium),
          ),
        ),
        if (drafts.running case final running?)
          _RunningCard(
            key: ValueKey('running-${running.id}'),
            workspaceId: widget.workspaceId,
            draft: running,
            book: widget.book,
          ),
        if (widget.offline && drafts.unsaved.isNotEmpty) Text(l10n.memberTimerWaits),
        for (final draft in drafts.unsaved)
          _DraftCard(workspaceId: widget.workspaceId, draft: draft, book: widget.book),
      ],
    );
  }
}

/// What the device could not read of the timer: asked again when it did not answer, begun anew when it is no timer.
class _Unread extends ConsumerWidget {
  const _Unread({required this.workspaceId, required this.error});

  final String workspaceId;
  final Object error;

  /// Begins with an empty timer once the person agreed.
  Future<void> _again(BuildContext context, WidgetRef ref, TimeDraftsUnreadable unreadable) async {
    final l10n = context.l10n;
    final sure = await askAboutTimer(
      context,
      title: l10n.memberTimerAgain,
      why: l10n.memberTimerAgainWhy,
      yes: l10n.commonStart,
      name: 'member-timer-again-confirm',
    );
    if (!sure || !context.mounted) return;
    await changeTimer(context, 'begin again', () async {
      await ref.read(timeDraftsProvider(workspaceId).notifier).beginAgain(unreadable);
      return true;
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, unreadable = error;
    return Semantics(
      liveRegion: true,
      child: unreadable is TimeDraftsUnreadable
          ? InlineBanner(
              icon: Icons.timer_off_outlined,
              text: l10n.memberTimerUnreadable,
              actionLabel: l10n.memberTimerAgain,
              actionKey: const ValueKey('member-timer-again'),
              onAction: () => unawaited(_again(context, ref, unreadable)),
            )
          : ReadFailureBanner(
              error: error,
              refusal: l10n.memberTimerSilent,
              retryKey: const ValueKey('member-timer-retry'),
              onRetry: () => ref.read(timeDraftsProvider(workspaceId).notifier).readAgain(),
            ),
    );
  }
}

/// The timer that runs: for what, since when and how long, and the way to say what it is for.
class _RunningCard extends ConsumerWidget {
  const _RunningCard({super.key, required this.workspaceId, required this.draft, required this.book});

  final String workspaceId;
  final TimeDraft draft;
  final MemberTimeBook? book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, format = appFormatOf(context), theme = Theme.of(context).textTheme;
    final calendar = ref.watch(businessCalendarProvider), began = projectWall(calendar, draft.start);
    final today = projectToday(calendar, ref.read(clockProvider).now());
    final hour = format.wallTime(began);
    final since = projectDay(began) == projectDay(today) ? hour : '${format.date(began)}, $hour';
    return Card(
      key: const ValueKey('member-timer-running'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.xs,
          children: [
            _Elapsed(draft: draft),
            if (draft.label.isNotEmpty) Text(draft.label, style: theme.titleSmall),
            Text([?book?.project(draft.project)?.title, l10n.absenceSince(since)].join(' · ')),
            Text(l10n.memberTimerHere, style: theme.bodySmall),
            TextButton(
              key: const ValueKey('member-timer-describe'),
              onPressed: () => unawaited(
                openTimerWords(context, workspaceId: workspaceId, book: book ?? const MemberTimeBook(), draft: draft),
              ),
              child: Text(l10n.memberTimerDescribe),
            ),
          ],
        ),
      ),
    );
  }
}

/// How long [draft] has run. It is drawn anew every second while the page is open and in front, and only then; a screen
/// reader is told the time it had when the page came to the front, not every second.
class _Elapsed extends ConsumerStatefulWidget {
  const _Elapsed({required this.draft});

  final TimeDraft draft;

  @override
  ConsumerState<_Elapsed> createState() => _ElapsedState();
}

class _ElapsedState extends ConsumerState<_Elapsed> {
  /// How often the time is drawn anew.
  static const _tick = Duration(seconds: 1);

  late final AppLifecycleListener _app;
  Timer? _second;
  late Duration _shown = _now, _said = _now;

  /// How long it has run at this moment.
  Duration get _now => widget.draft.ranFor(ref.read(clockProvider).now());

  @override
  void initState() {
    super.initState();
    _app = AppLifecycleListener(onShow: () => setState(() => _run(front: true)), onHide: () => _run(front: false));
  }

  /// A page that another one covers stands still, too.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run(front: TickerMode.valuesOf(context).enabled);
  }

  /// Goes on every second while the page is in [front], and stands still otherwise.
  void _run({required bool front}) {
    _second?.cancel();
    _second = front ? Timer.periodic(_tick, (_) => setState(() => _shown = _now)) : null;
    if (front) _shown = _said = _now;
  }

  @override
  void dispose() {
    _second?.cancel();
    _app.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String two(int n) => '$n'.padLeft(2, '0');
    return Semantics(
      key: const ValueKey('member-timer-elapsed'),
      container: true,
      excludeSemantics: true,
      label: l10n.memberTimerRuns(projectTimeText(l10n, appFormatOf(context), _said.inMinutes)),
      child: Text(
        '${_shown.inHours}:${two(_shown.inMinutes % 60)}:${two(_shown.inSeconds % 60)}',
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    );
  }
}

/// A time that ended and is not saved yet, with the words of the server where it refused it.
class _DraftCard extends ConsumerWidget {
  const _DraftCard({required this.workspaceId, required this.draft, required this.book});

  final String workspaceId;
  final TimeDraft draft;
  final MemberTimeBook? book;

  /// Takes the draft out once the person agreed.
  Future<void> _discard(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final sure = await askAboutTimer(
      context,
      title: l10n.memberTimerDiscardAsk,
      why: l10n.memberTimerDiscardWhy,
      yes: l10n.biEditorDiscard,
      name: 'member-timer-discard-confirm',
    );
    if (!sure || !context.mounted) return;
    await changeTimer(
      context,
      'discard',
      () => ref.read(timeDraftsProvider(workspaceId).notifier).change((d) => d.without({draft.id})),
    );
  }

  /// Asks for the rate the draft was refused without on [project]; once it is there the draft says nothing of it any more.
  Future<void> _setRate(BuildContext context, WidgetRef ref, MemberProject project) async {
    final stays = context.l10n.memberTimeNoRateOwn;
    final said = await setOwnRate(ref, workspaceId, project: project, stays: stays);
    if (!context.mounted) return;
    if (said != null) {
      // left open it needs no word: the card says it still
      if (said != stays) AppSnack.error(context, said);
      return;
    }
    await changeTimer(context, 'rate', () async {
      await ref.read(timeDraftsProvider(workspaceId).notifier).settle((d) => d.unrefused(draft.id));
      return true;
    });
  }

  /// Opens the form on [book], filled from the draft.
  void _finish(BuildContext context, WidgetRef ref, MemberTimeBook book) {
    final calendar = ref.read(businessCalendarProvider);
    final today = projectToday(calendar, ref.read(clockProvider).now());
    unawaited(
      openMemberTime(
        context,
        workspaceId: workspaceId,
        book: book,
        clock: (today: today, calendar: calendar),
        timed: draft,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, book = this.book, theme = Theme.of(context);
    final line = memberTimeLine(
      l10n,
      appFormatOf(context),
      ref.watch(businessCalendarProvider),
      book?.project(draft.project),
      draft.span(ref.watch(businessCalendarProvider)),
    );
    // the device keeps the words the person read, also those from before they could set the rate themselves
    final unrated =
        ref.watch(joinsProjectsProvider) && {l10n.memberTimeNoRate, l10n.memberTimeNoRateOwn}.contains(draft.refusal);
    final project = book?.project(draft.project);
    return Card(
      key: ValueKey('member-timer-draft-${draft.id}'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.xs,
          children: [
            if (draft.label.isNotEmpty) Text(draft.label, style: theme.textTheme.titleSmall),
            Text(line),
            StatusChip(label: l10n.memberTimerUnsaved, tone: StatusTone.warn, whole: true),
            if (draft.refusal case final words?)
              Text(unrated ? l10n.memberTimeNoRateOwn : words, style: TextStyle(color: theme.colorScheme.error)),
            Wrap(
              children: [
                if (unrated && project != null)
                  TextButton(
                    key: ValueKey('member-timer-set-rate-${draft.id}'),
                    onPressed: () => unawaited(_setRate(context, ref, project)),
                    child: Text(l10n.projectTeamRateSet),
                  ),
                // where every project is closed there is nothing to save it on; the page says so
                if (book == null || book.open.isNotEmpty)
                  TextButton(
                    key: ValueKey('member-timer-finish-${draft.id}'),
                    onPressed: book == null ? null : () => _finish(context, ref, book),
                    child: Text(l10n.memberTimerFinish),
                  ),
                TextButton(
                  key: ValueKey('member-timer-discard-${draft.id}'),
                  onPressed: () => unawaited(_discard(context, ref)),
                  child: Text(l10n.biEditorDiscard),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
