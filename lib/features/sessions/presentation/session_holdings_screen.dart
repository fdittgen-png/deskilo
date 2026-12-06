// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- What I hold: a person's passes, trials, single sessions and memberships in this business, with
// what is left and until when, the dates one is frozen and what a membership's quota has used this week or month; then
// their monthly subscriptions, with their price, the next month billing will take and the day a pause, a cancellation or
// an end takes effect. Only the business changes a subscription; the page says so and never offers it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider, myMemberProvider;
import '../providers/session_holding_providers.dart';
import 'session_product_words.dart';

class SessionHoldingsScreen extends ConsumerWidget {
  const SessionHoldingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final memberId = ref.watch(myMemberProvider).value?.id;
    final today = ref.watch(businessDateOfProvider)(ref.watch(clockProvider).now());
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(l10n.sessionHoldingsTitle),
        actions: [HelpDot(l10n.sessionHoldingsTitle, anchor: HelpAnchor.sessionHoldings)],
      ),
      body: workspaceId == null || memberId == null
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: AppSpacing.gutterAll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l10n.sessionHoldingsSubtitle),
                      const FormGap(),
                      AsyncReadBody<SessionHoldings>.part(
                        value: ref.watch(memberSessionHoldingsProvider((workspaceId: workspaceId, memberId: memberId))),
                        onRetry: () => ref.invalidate(
                          memberSessionHoldingsProvider((workspaceId: workspaceId, memberId: memberId)),
                        ),
                        data: (holdings) => _Holdings(holdings: holdings, today: today),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _Holdings extends StatelessWidget {
  const _Holdings({required this.holdings, required this.today});

  final SessionHoldings holdings;
  final DateTime today;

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
        for (final e in held) _entitlement(l10n, format, e),
        if (holdings.subscriptions.isNotEmpty) ...[
          const FormGap.large(),
          Text(l10n.sessionSubscriptionsSection, style: titles),
          Text(l10n.sessionSubscriptionHowToChange, style: Theme.of(context).textTheme.bodySmall),
          const FormGap.small(),
          for (final s in holdings.subscriptions) _subscription(l10n, format, s),
        ],
        if (over.isNotEmpty) ...[
          const FormGap.large(),
          Text(l10n.sessionHeldOverSection, style: titles),
          const FormGap.small(),
          for (final e in over) _entitlement(l10n, format, e),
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
    return Card(
      key: ValueKey('session-held-${e.id}'),
      child: ListTile(title: Text(e.name), subtitle: Text(lines.join('\n'))),
    );
  }

  Widget _subscription(AppLocalizations l10n, AppFormat format, HeldSubscription s) {
    final next = s.nextBilledMonth(today);
    final lines = <String>[
      l10n.sessionSubscriptionPrice(format.money(s.priceMinor, currency: s.currency)),
      sessionProductTerms(l10n, kind: SessionProductKind.membership, quotaPeriod: s.quotaPeriod, quota: s.quota),
      if (s.stateFrom case final from? when s.state == HeldSubscriptionState.paused)
        l10n.sessionSubscriptionPausedFrom(format.calendarDay(from))
      else if (s.stateFrom case final from?)
        l10n.sessionSubscriptionCancelledFrom(format.calendarDay(from)),
      if (s.endDate case final end?) l10n.sessionSubscriptionEndsOn(format.calendarDay(end)),
      if (next != null)
        l10n.sessionSubscriptionNext(format.dates(DateShape.monthYear).format(next))
      else
        l10n.sessionSubscriptionNoNext,
    ];
    return Card(
      key: ValueKey('session-subscription-${s.id}'),
      child: ListTile(title: Text(s.name), subtitle: Text(lines.join('\n'))),
    );
  }
}
