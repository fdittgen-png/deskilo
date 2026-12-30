// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The date a test business stands on, on every page of it: under the strip of the test business, for everybody who works there.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart';
import '../../core/net/net_timeouts.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock_doubt.dart';
import '../../core/trace/guarded.dart';
import '../../core/ui/adaptive/window_class.dart';
import '../../features/workspace/application/system_date_commands.dart';
import '../../features/workspace/domain/workspace_clock.dart';
import '../../features/workspace/presentation/clock_words.dart';
import '../../features/workspace/providers/workspace_clock_providers.dart';
import '../router.dart';

/// Says which date is in force in the test business [workspaceId], leads its owner to the page that changes it, and asks for a second
/// look at open forms when somebody else changed it. Nothing stands here while the business has real time.
class ChosenDateBanner extends ConsumerStatefulWidget {
  const ChosenDateBanner(this.workspaceId, {super.key});

  final String workspaceId;

  @override
  ConsumerState<ChosenDateBanner> createState() => _ChosenDateBannerState();
}

class _ChosenDateBannerState extends ConsumerState<ChosenDateBanner> {
  String get _id => widget.workspaceId;

  /// The way back to real time was pressed and waits for the answer to its one question.
  bool _asksReset = false;

  /// Whether the date is on its way for so long that the person should know.
  bool _late = false;
  Timer? _patience;

  @override
  void initState() {
    super.initState();
    clockDoubts.addListener(_readAgain);
    _patience = Timer(NetTimeouts.businessDateLate, () => setState(() => _late = true));
  }

  @override
  void dispose() {
    clockDoubts.removeListener(_readAgain);
    _patience?.cancel();
    super.dispose();
  }

  /// A call was refused for an old date: the new one is read, and with it the next call goes through.
  void _readAgain() => ref.invalidate(workspaceClockProvider(_id));

  /// Gives the business real time again, after the question; a refusal is said and the date stays.
  Future<void> _reset(WorkspaceClock clock) async {
    setState(() => _asksReset = false);
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'going back to real time failed',
      action: () => ref.read(systemDateCommandsProvider(_id).notifier).reset(revision: clock.revision),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, read = ref.watch(workspaceClockProvider(_id)), seen = ref.watch(seenClockRevisionProvider(_id));
    final clock = read.value?.clock;
    if (clock == null) {
      // A real business, or a server older than the chosen date: nothing to say. Nor about a date that is only just on its way.
      // #4414 kept: the strip below says that the date is missing, with its own Try again
      if (read.hasValue || !read.hasError && !_late) return const SizedBox.shrink();
      return _Strip(
        stripKey: 'chosen-date-unread',
        text: l10n.systemDateUnread,
        actions: [('action', l10n.commonRetry, _readAgain)],
      );
    }
    // The first date a device sees is the one its forms are opened with.
    if (seen == null) scheduleMicrotask(() => mounted ? ref.read(seenClockRevisionProvider(_id).notifier).saw(clock.revision) : null);
    final changed = seen != null && seen != clock.revision;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // one strip at a time: after a change by somebody else it says the new date and asks for a second look
        if (clock.dated && !changed && clock.mayChange && _asksReset)
          // the question stands in the strip itself: this place is above the pages, where no dialog can open
          _Strip(
            stripKey: 'chosen-date-reset',
            text: l10n.systemDateResetAsk,
            actions: [
              ('yes', l10n.systemDateReset, () => unawaited(_reset(clock))),
              ('no', l10n.commonCancel, () => setState(() => _asksReset = false)),
            ],
          )
        else if (clock.dated && !changed)
          _Strip(
            stripKey: 'chosen-date-banner',
            text: _said(clock),
            actions: [
              if (clock.mayChange) ...[
                ('action', l10n.systemDateChange, () => unawaited(ref.read(routerProvider).push(Routes.systemDate))),
                ('reset', l10n.systemDateReset, () => setState(() => _asksReset = true)),
              ],
            ],
          ),
        if (changed)
          _Strip(
            stripKey: 'chosen-date-changed',
            text: l10n.systemDateLookAgain(clockMoment(ref.watch(appFormatProvider), clock, clock.now)),
            actions: [('action', l10n.systemDateLooked, () => ref.read(seenClockRevisionProvider(_id).notifier).saw(clock.revision))],
          ),
      ],
    );
  }

  /// The date in force, with the days that still wait.
  String _said(WorkspaceClock clock) {
    final l10n = context.l10n, at = clockMoment(ref.watch(appFormatProvider), clock, clock.now);
    final said = l10n.systemDateBanner(at, clock.timezone);
    return clock.daysLeft == 0 ? said : '$said · ${l10n.systemDateWaiting(clock.daysLeft)}';
  }
}

/// One line of the banner with the things to do about it, each with its key, its word and its action.
class _Strip extends StatelessWidget {
  const _Strip({required this.stripKey, required this.text, required this.actions});

  final String stripKey, text;
  final List<(String key, String word, VoidCallback act)> actions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Large text leaves no room beside a button on a phone, and two never have it: they go under the sentence then.
    final under = MediaQuery.textScalerOf(context).scale(1) > 1.3 || actions.length > 1 && WindowClass.of(context) == WindowClass.compact;
    final buttons = actions.isEmpty
        ? null
        : Wrap(
            children: [
              for (final (key, word, act) in actions)
                TextButton(
                  key: ValueKey('$stripKey-$key'),
                  onPressed: act,
                  child: Text(word, style: TextStyle(color: scheme.onTertiaryContainer)),
                ),
            ],
          );
    return Material(
      key: ValueKey(stripKey),
      color: scheme.tertiaryContainer,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Row(
            children: [
              Icon(Icons.event_outlined, size: 16, color: scheme.onTertiaryContainer),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        liveRegion: true,
                        child: Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onTertiaryContainer)),
                      ),
                      if (under) ?buttons,
                    ],
                  ),
                ),
              ),
              if (!under) ?buttons,
            ],
          ),
        ),
      ),
    );
  }
}
