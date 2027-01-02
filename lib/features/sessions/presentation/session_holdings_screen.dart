// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- What I hold: a person's passes, trials, single sessions and memberships in this business, with
// what is left and until when, the dates one is frozen and what a membership's quota has used this week or month; then
// their monthly subscriptions, with their price, the next month billing will take and the day a pause, a cancellation or
// an end takes effect. Its holder ends one here, with the month that runs; any other change is the business's, and the page
// says so.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../../core/ui/kit/master_list_page.dart' show MasterListMetrics;
import '../../../core/ui/kit/page_bar.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, myMemberProvider;
import '../providers/session_holding_providers.dart';
import 'bought_passes_card.dart';
import 'session_product_words.dart';
import 'session_subscription_end.dart';
import 'session_subscription_words.dart';
import 'widgets/session_setup_grid.dart';

class SessionHoldingsScreen extends ConsumerWidget {
  const SessionHoldingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final memberId = ref.watch(myMemberProvider).value?.id;
    final today = ref.watch(businessDateOfProvider)(ref.watch(clockProvider).now());
    // #4794 -- the page's own bar (its way back where it was reached by a link), and the cards side by side as wide as
    // the page is, never a phone's column in the middle of the desk
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.sessionHoldingsTitle,
        actions: [HelpDot(l10n.sessionHoldingsTitle, anchor: HelpAnchor.sessionHoldings)],
      ),
      body: workspaceId == null || memberId == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: MasterListMetrics.introMaxWidth),
                      child: Text(l10n.sessionHoldingsSubtitle),
                    ),
                  ),
                  const FormGap(),
                  AsyncReadBody<SessionHoldings>.part(
                    value: ref.watch(memberSessionHoldingsProvider((workspaceId: workspaceId, memberId: memberId))),
                    onRetry: () => ref.invalidate(
                      memberSessionHoldingsProvider((workspaceId: workspaceId, memberId: memberId)),
                    ),
                    data: (holdings) => _Holdings(
                      holdings: holdings,
                      today: today,
                      onEnd: (s, day) => _end(context, ref, (workspaceId: workspaceId, memberId: memberId), s, day),
                    ),
                  ),
                  const FormGap(),
                  BoughtPassesCard(workspace: workspaceId),
                ],
              ),
            ),
    );
  }

  /// Asks the holder whether [s] ends on [day], and ends it; what they hold is read again whatever came of it.
  Future<void> _end(
    BuildContext context,
    WidgetRef ref,
    ({String workspaceId, String memberId}) read,
    HeldSubscription s,
    String day,
  ) async {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    // the server says the last day: the month may have turned since the question was asked
    var last = day;
    await askEndSubscription(
      context,
      question: l10n.endOwnSubscriptionQuestion(s.name, day),
      send: (ref) async {
        final answer = await ref.read(ownSubscriptionCommandsProvider).end(read.workspaceId, s.id);
        if (answer.lastDay case final set?) last = format.calendarDay(set);
        return answer.refused;
      },
      // no right of the business is missing here: the server knows no such subscription of this person
      refused: (e) => serverErrorCode(e) == DkCode.dkn01 ? l10n.refusalSubscriptionNotEnded : null,
      done: () => l10n.endSubscriptionDone(last),
    );
    if (context.mounted) ref.invalidate(memberSessionHoldingsProvider(read));
  }
}

/// What is held, what is subscribed to, and what is over.
class _Holdings extends StatelessWidget {
  const _Holdings({required this.holdings, required this.today, required this.onEnd});

  final SessionHoldings holdings;
  final DateTime today;

  /// Asks whether a subscription ends, its last day in words.
  final void Function(HeldSubscription subscription, String lastDay) onEnd;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final titles = Theme.of(context).textTheme.titleSmall;
    if (holdings.isEmpty) return Text(l10n.sessionHoldingsEmpty, key: const ValueKey('session-holdings-none'));
    final held = holdings.heldOn(today);
    final over = holdings.overOn(today);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SessionSetupGrid(active: [for (final e in held) _entitlement(l10n, format, e)], retired: const []),
        if (holdings.subscriptions.isNotEmpty) ...[
          const FormGap.large(),
          Text(l10n.sessionSubscriptionsSection, style: titles),
          Text(l10n.sessionSubscriptionHowToChange, style: Theme.of(context).textTheme.bodySmall),
          const FormGap.small(),
          SessionSetupGrid(
            active: [for (final s in holdings.subscriptions) _subscription(l10n, format, s)],
            retired: const [],
          ),
        ],
        if (over.isNotEmpty) ...[
          const FormGap.large(),
          Text(l10n.sessionHeldOverSection, style: titles),
          const FormGap.small(),
          SessionSetupGrid(active: [for (final e in over) _entitlement(l10n, format, e)], retired: const []),
        ],
      ],
    );
  }

  Widget _entitlement(AppLocalizations l10n, AppFormat format, HeldEntitlement e) {
    final lines = <String>[
      sessionProductKindName(l10n, e.kind),
      if (e.state == HeldState.pending) l10n.sessionHeldPending,
      if (e.state == HeldState.revoked) l10n.sessionHeldRevoked,
      if (e.kind.counted && e.sessionsLeft != null)
        l10n.sessionHeldLeft(e.sessionsLeft!, e.sessions ?? e.sessionsLeft!),
      if (e.usedInPeriodOf(today) case final used? when e.quotaPeriod == SessionQuotaPeriod.week)
        l10n.sessionHeldUsedThisWeek(used, e.quota!)
      else if (e.usedInPeriodOf(today) case final used?)
        l10n.sessionHeldUsedThisMonth(used, e.quota!),
      if (e.kind == SessionProductKind.membership && e.quota == null) l10n.sessionProductTermsUnlimited,
      switch (e.validUntil) {
        null => l10n.sessionHeldOpenEnd,
        final until when e.endedOn(today) => l10n.sessionHeldEnded(format.calendarDay(until)),
        final until => l10n.sessionHeldUntil(format.calendarDay(until)),
      },
      for (final f in e.freezesFrom(today))
        l10n.sessionHeldFrozen(format.calendarDay(f.from), format.calendarDay(f.to)),
    ];
    return _HeldCard(key: ValueKey('session-held-${e.id}'), title: e.name, lines: lines);
  }

  /// A subscription with where it stands, and its end while it has none.
  Widget _subscription(AppLocalizations l10n, AppFormat format, HeldSubscription s) {
    final lastDay = s.lastDayIfLeftOn(today);
    return _HeldCard(
      key: ValueKey('session-subscription-${s.id}'),
      title: s.name,
      lines: heldSubscriptionLines(l10n, format, s, today),
      action: lastDay == null
          ? null
          : TextButton(
              key: ValueKey('subscription-end-${s.id}'),
              onPressed: () => onEnd(s, format.calendarDay(lastDay)),
              child: Text(l10n.endSubscription),
            ),
    );
  }
}

/// #4794 -- one thing held as the kit's card: its name, and what is left of it and until when below.
class _HeldCard extends StatelessWidget {
  const _HeldCard({super.key, required this.title, required this.lines, this.action});

  final String title;
  final List<String> lines;

  /// What can be done with it, under what is said of it.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return KitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          Text(lines.join('\n'), style: theme.textTheme.bodyMedium),
          if (action case final action?) Align(alignment: AlignmentDirectional.centerEnd, child: action),
        ],
      ),
    );
  }
}
