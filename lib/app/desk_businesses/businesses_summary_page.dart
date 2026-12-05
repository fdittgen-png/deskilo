// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4621 -- the summary of every business a person runs, the page they open on: one card per business with today's
// bookings and sessions, the decisions waiting for them, and what is owed to it in its own currency; a business whose
// figures they may not read says why, one that did not answer says so and keeps its Try again, and the others are
// shown all the same. A tap opens the business, or what needs the person there. Amounts are added only within one
// currency. A grid of cards when the window is wide, one column on a phone.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/help/help_anchors.dart';
import '../../core/help/help_dot.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart';
import '../../core/session/session_source.dart';
import '../../core/storage/start_page_store.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/form_kit.dart';
import '../../core/ui/kit/page_title.dart';
import '../../features/workspace/domain/businesses_summary.dart';
import '../../features/workspace/providers/active_workspace_providers.dart';
import '../../features/workspace/providers/businesses_summary_providers.dart';
import '../../l10n/app_localizations.dart';
import '../route_classes.dart' show kDefaultHome;
import 'business_decisions.dart';

/// The width a card takes in the grid.
const double _cardWidth = 360;

class BusinessesSummaryPage extends ConsumerWidget {
  const BusinessesSummaryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: PageTitle(l10n.businessesSummaryTitle),
        actions: [HelpDot(l10n.businessesSummaryTitle, anchor: HelpAnchor.businessesSummary)],
      ),
      body: SingleChildScrollView(
        padding: AppSpacing.gutterAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.businessesSummarySubtitle),
            const FormGap(),
            AsyncReadBody<List<BusinessSummary>>.part(
              value: ref.watch(businessesSummaryProvider),
              onRetry: () => ref.invalidate(businessesSummaryProvider),
              data: (rows) => _Businesses(rows: rows),
            ),
            const FormGap(),
            const _StartChoice(),
          ],
        ),
      ),
    );
  }
}

class _Businesses extends StatelessWidget {
  const _Businesses({required this.rows});

  final List<BusinessSummary> rows;

  @override
  Widget build(BuildContext context) {
    final totals = summaryTotalsOf(rows);
    return LayoutBuilder(
      builder: (context, box) {
        final cards = [for (final row in rows) _BusinessCard(row: row)];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final total in totals) _TotalLine(total: total),
            if (totals.isNotEmpty) const FormGap(),
            if (box.maxWidth >= 2 * _cardWidth)
              Wrap(
                spacing: AppSpacing.md,
                runSpacing: AppSpacing.md,
                children: [for (final card in cards) SizedBox(width: _cardWidth, child: card)],
              )
            else
              ...cards,
          ],
        );
      },
    );
  }
}

class _TotalLine extends StatelessWidget {
  const _TotalLine({required this.total});

  final SummaryCurrencyTotal total;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final amount = appFormatOf(context).money(total.overdueMinor, currency: total.currency);
    return Text(
      key: ValueKey('businesses-total-${total.currency}'),
      total.incomplete
          ? l10n.businessesSummaryTotalIncomplete(total.currency, total.businesses, amount)
          : l10n.businessesSummaryTotal(total.currency, total.businesses, amount),
    );
  }
}

class _BusinessCard extends ConsumerWidget {
  const _BusinessCard({required this.row});

  final BusinessSummary row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Card(
      key: ValueKey('business-${row.workspaceId}'),
      child: InkWell(
        onTap: () => _open(context, ref, kDefaultHome),
        child: Padding(
          padding: AppSpacing.lgAll,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(row.name, style: theme.textTheme.titleMedium),
              const FormGap.small(),
              if (row.failed) ...[
                Text(l10n.businessesSummaryNotAnswered),
                TextButton(
                  key: ValueKey('business-retry-${row.workspaceId}'),
                  onPressed: () => ref.invalidate(businessesSummaryProvider),
                  child: Text(l10n.commonRetry),
                ),
              ] else ...[
                Text(_todayLine(l10n, row)),
                _Decisions(row: row, onOpen: () => _open(context, ref, Routes.events)),
                ..._money(context, ref, row),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _todayLine(AppLocalizations l10n, BusinessSummary row) => row.sessionsToday == null
      ? l10n.businessesSummaryBookingsToday(row.bookingsToday ?? 0)
      : l10n.businessesSummaryToday(row.bookingsToday ?? 0, row.sessionsToday ?? 0);

  List<Widget> _money(BuildContext context, WidgetRef ref, BusinessSummary row) {
    final l10n = context.l10n;
    return switch (row.withheld) {
      SummaryWithheld.notPermitted => [Text(l10n.businessesSummaryNotPermitted)],
      SummaryWithheld.notEnabled => [Text(l10n.businessesSummaryNotEnabled)],
      SummaryWithheld.none => [
        Text(l10n.businessesSummaryUnpaid(row.unpaidCount ?? 0)),
        if ((row.overdueCount ?? 0) > 0)
          TextButton(
            key: ValueKey('business-overdue-${row.workspaceId}'),
            onPressed: () => _open(context, ref, Routes.invoices),
            child: Text(
              row.overdueMinor == null
                  ? l10n.businessesSummaryOverdueCount(row.overdueCount ?? 0)
                  : l10n.businessesSummaryOverdue(
                      row.overdueCount ?? 0,
                      appFormatOf(context).money(row.overdueMinor ?? 0, currency: row.currency),
                    ),
            ),
          ),
      ],
    };
  }

  /// Opens the business, then [to] in it; nothing when the person changed in between.
  Future<void> _open(BuildContext context, WidgetRef ref, String to) async {
    final router = GoRouter.of(context);
    final principal = ref.read(sessionStateProvider).value;
    await ref.read(activeWorkspaceIdProvider.notifier).select(row.workspaceId);
    if (!context.mounted || ref.read(sessionStateProvider).value != principal) return;
    router.go(to);
  }
}

/// The decisions waiting for the person in one business, read on its own: while it is read nothing is said, and a
/// failed read says so and keeps its Try again; the card is shown all the same.
class _Decisions extends ConsumerWidget {
  const _Decisions({required this.row, required this.onOpen});

  final BusinessSummary row;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return ref.watch(businessDecisionsProvider(row.workspaceId)).when(
      loading: () => Text(l10n.businessesSummaryDecisionsReading),
      // #4414 kept: one line of a card; a failed read says so there and keeps its Try again, the card stays.
      error: (_, _) => TextButton(
        key: ValueKey('business-decisions-retry-${row.workspaceId}'),
        onPressed: () => ref.invalidate(businessDecisionsProvider(row.workspaceId)),
        child: Text(l10n.businessesSummaryDecisionsFailed),
      ),
      data: (n) => n == 0
          ? Text(l10n.businessesSummaryDecisionsNone)
          : TextButton(
              key: ValueKey('business-decisions-${row.workspaceId}'),
              onPressed: onOpen,
              child: Text(l10n.businessesSummaryDecisions(n)),
            ),
    );
  }
}

/// Where the person opens: the summary, or the last business they used.
class _StartChoice extends ConsumerWidget {
  const _StartChoice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final page = ref.watch(startPageProvider).value ?? StartPage.summary;
    return SwitchListTile(
      key: const ValueKey('businesses-open-last'),
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.businessesSummaryOpenLast),
      subtitle: Text(l10n.businessesSummaryOpenLastHint),
      value: page == StartPage.lastBusiness,
      onChanged: (last) => chooseStartPage(ref, last ? StartPage.lastBusiness : StartPage.summary),
    );
  }
}
