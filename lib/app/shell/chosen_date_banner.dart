// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The date a test business stands on, on every page of it: under the strip of the test business, for everybody who works there.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/time/clock_doubt.dart';
import '../../core/ui/async_read_body.dart';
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

  @override
  void initState() {
    super.initState();
    clockDoubts.addListener(_readAgain);
  }

  @override
  void dispose() {
    clockDoubts.removeListener(_readAgain);
    super.dispose();
  }

  /// A call was refused for an old date: the new one is read, and with it the next call goes through.
  void _readAgain() => ref.invalidate(workspaceClockProvider(_id));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, read = ref.watch(workspaceClockProvider(_id)), seen = ref.watch(seenClockRevisionProvider(_id));
    final clock = read.value?.clock;
    if (clock == null) {
      if (read.isLoading) return const SizedBox.shrink(); // nothing is said about a date that is on its way
      return AsyncReadBody.part(
        value: read,
        onRetry: _readAgain,
        retryKey: const ValueKey('chosen-date-unread-action'),
        refusal: (_) => l10n.systemDateUnread,
        data: (_) => const SizedBox.shrink(),
      );
    }
    // The first date a device sees is the one its forms are opened with.
    if (seen == null) scheduleMicrotask(() => mounted ? ref.read(seenClockRevisionProvider(_id).notifier).saw(clock.revision) : null);
    final changed = seen != null && seen != clock.revision;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // one strip at a time: after a change by somebody else it says the new date and asks for a second look
        if (clock.dated && !changed)
          _Strip(
            stripKey: 'chosen-date-banner',
            text: _said(clock),
            action: clock.mayChange ? l10n.systemDateChange : null,
            onAction: () => unawaited(ref.read(routerProvider).push(Routes.systemDate)),
          ),
        if (changed)
          _Strip(
            stripKey: 'chosen-date-changed',
            text: l10n.systemDateLookAgain(clockMoment(ref.watch(appFormatProvider), clock, clock.now)),
            action: l10n.systemDateLooked,
            onAction: () => ref.read(seenClockRevisionProvider(_id).notifier).saw(clock.revision),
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

/// One line of the banner with at most one thing to do.
class _Strip extends StatelessWidget {
  const _Strip({required this.stripKey, required this.text, required this.action, required this.onAction});

  final String stripKey, text;
  final String? action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Large text leaves no room beside the button on a phone: it goes under the sentence then.
    final under = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final button = action == null
        ? null
        : TextButton(
            key: ValueKey('$stripKey-action'),
            onPressed: onAction,
            child: Text(action!, style: TextStyle(color: scheme.onTertiaryContainer)),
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
                      if (under) ?button,
                    ],
                  ),
                ),
              ),
              if (!under) ?button,
            ],
          ),
        ),
      ),
    );
  }
}
