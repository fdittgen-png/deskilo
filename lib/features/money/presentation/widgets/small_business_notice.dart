// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../providers/credit_providers.dart';
import '../../providers/money_workspace_seam.dart';
import '../../providers/small_business_providers.dart';

/// Tells a seller on the small-business exemption (franchise, § 19 UStG) when its net turnover of the year nears or has
/// passed a limit that ends it, what of it the till sold, and on which day it passed. Nothing for any other regime, country
/// or currency. It only tells: the VAT setting of the business stays as it is.
class SmallBusinessNotice extends ConsumerWidget {
  const SmallBusinessNotice({
    super.key,
    required this.exempt,
    required this.country,
    required this.currency,
  });

  /// Whether the seller's VAT regime is the small-business exemption.
  final bool exempt;
  final String country;
  final String currency;

  /// How many documents that do not count are named; the rest is a number.
  static const _named = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!exempt) return const SizedBox.shrink();
    final read = ref.watch(smallBusinessStandingProvider((country: country, currency: currency)));
    final l10n = context.l10n;
    if (read.hasError) {
      return _Notices([
        ReadFailureBanner(
          key: const ValueKey('small-business-unknown'),
          error: read.error!,
          refusal: l10n.smallBusinessUnknown,
          retryKey: const ValueKey('small-business-retry'),
          onRetry: () => readSmallBusinessAgain(ref, country: country, currency: currency),
        ),
      ]);
    }
    final standing = read.settled;
    if (standing == null) return const SizedBox.shrink();
    final running = standing.running;
    final alerts = smallBusinessAlerts(standing);
    final sellsAtTill = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterTillSessions);
    final news = smallBusinessTillNews(standing);
    return _Notices([
      for (final (i, alert) in alerts.indexed)
        InlineBanner(
          key: ValueKey(i == 0 ? 'small-business-notice' : 'small-business-notice-$i'),
          icon: Icons.warning_amber_outlined,
          text: _alertText(context, alert),
          severity: alert.limit.ends ? InlineBannerSeverity.error : InlineBannerSeverity.info,
        ),
      if ((alerts.isNotEmpty || running.unpaidMatters) && running.countedOn != CountedOn.unknown)
        InlineBanner(
          key: const ValueKey('small-business-counted-on'),
          icon: Icons.event_available_outlined,
          text: _countedOnText(context, running),
          severity: InlineBannerSeverity.info,
        ),
      if (news.isNotEmpty) _TillNews(news: news, country: country, currency: currency),
      if (running.notCounted.isNotEmpty)
        InlineBanner(
          key: const ValueKey('small-business-not-counted'),
          icon: Icons.info_outline,
          text: l10n.smallBusinessNotCounted(
            '${running.year}',
            _namesOf(context, running.notCounted),
            running.notCounted.skip(_named).length,
          ),
          severity: InlineBannerSeverity.info,
        ),
      if (running.undated.isNotEmpty)
        InlineBanner(
          key: const ValueKey('small-business-undated'),
          icon: Icons.event_busy_outlined,
          text: l10n.smallBusinessUndated(
            _namesOf(context, running.undated),
            running.undated.skip(_named).length,
            '${running.year}',
          ),
          severity: InlineBannerSeverity.info,
        ),
      if (standing.running.betweenRules.isNotEmpty || standing.before.betweenRules.isNotEmpty)
        InlineBanner(
          key: const ValueKey('small-business-between-rules'),
          icon: Icons.event_busy_outlined,
          text: _betweenRulesText(context, standing),
          severity: InlineBannerSeverity.info,
        ),
      if (!running.tillCounted && sellsAtTill)
        InlineBanner(
          key: const ValueKey('small-business-till-not-counted'),
          icon: Icons.info_outline,
          text: l10n.smallBusinessTillNotCounted,
          severity: InlineBannerSeverity.info,
        ),
    ]);
  }

  /// The first of [documents] with their amounts, each in its own currency.
  String _namesOf(BuildContext context, List<NotCountedDocument> documents) {
    final format = appFormatOf(context);
    return [
      for (final d in documents.take(_named)) '${d.number} (${format.moneyIn(d.currency).formatMinor(d.amountMinor)})',
    ].join(', ');
  }

  /// The goods that count in no year, of both years of [standing]: the turnover of the year before still decides about this one.
  String _betweenRulesText(BuildContext context, SmallBusinessStanding standing) {
    final l10n = context.l10n;
    final years = [standing.before, standing.running].where((y) => y.betweenRules.isNotEmpty);
    final documents = [for (final y in years) ...y.betweenRules];
    final sum = years.fold(0, (total, y) => total + y.betweenRulesMinor);
    final text = l10n.smallBusinessBetweenRules(
      _namesOf(context, documents),
      documents.skip(_named).length,
      documents.length,
      appFormatOf(context).moneyIn(currency).formatMinor(sum),
    );
    return years.every((y) => y.countedOnConfirmed) ? text : l10n.smallBusinessRuleUnconfirmed(text);
  }

  /// On which day an invoice counts here, whether that rule is confirmed, and what of [running] waits for its money: the turnover is smaller by it.
  String _countedOnText(BuildContext context, SmallBusinessTurnover running) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(currency);
    final open = running.unpaidMinor;
    final day = l10n.smallBusinessCountedOn(running.countedOn.name);
    return [
      if (running.countedOnConfirmed) day else l10n.smallBusinessRuleUnconfirmed(day),
      if (open > 0) l10n.smallBusinessUnpaid(money.formatMinor(open), running.unpaidCount),
      if (open < 0) l10n.smallBusinessToGiveBack(money.formatMinor(-open)),
    ].join(' ');
  }

  /// What [alert] says: the turnover, the limit and the day, then the part of the till and what no invoice says.
  String _alertText(BuildContext context, SmallBusinessAlert alert) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(currency);
    final limit = alert.limit;
    final measures = limit.servicesOnly ? 'services' : 'everything';
    final turnover = money.formatMinor(limit.measuredMinor);
    final figure = money.formatMinor(limit.limitMinor);
    final passedOn = limit.passedOn;
    final day = passedOn == null ? '' : format.calendarDay(passedOn);
    final atOnce = limit.effect == ThresholdEffect.immediate;
    final year = '${alert.year.year}';
    final message = switch ((alert.ended, limit.ends)) {
      (true, _) when atOnce => l10n.smallBusinessEndedOnDay(measures, year, turnover, day, figure),
      (true, _) => l10n.smallBusinessEndedWithYear(measures, year, turnover, day, figure),
      (false, true) when atOnce => l10n.smallBusinessPassedImmediate(measures, turnover, day, figure),
      (false, true) => l10n.smallBusinessPassedNextYear(measures, turnover, day, figure),
      (false, false) when atOnce => l10n.smallBusinessNearImmediate(measures, turnover, figure),
      (false, false) => l10n.smallBusinessNearNextYear(measures, turnover, figure),
    };
    return [
      if (limit.confirmed) message else l10n.smallBusinessMessageUnconfirmed(message),
      if (limit.tillMinor != 0) l10n.smallBusinessTillPart(money.formatMinor(limit.tillMinor)),
      if (limit.servicesOnly && alert.year.unsaidMinor != 0)
        l10n.smallBusinessUnsaid(money.formatMinor(alert.year.unsaidMinor)),
    ].join(' ');
  }
}

/// The notice of the open business, for a page that does not hold its settings: a business that sells only at its till never
/// opens Invoicing.
class OpenBusinessSmallBusinessNotice extends ConsumerWidget {
  const OpenBusinessSmallBusinessNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final business = ref.watch(invoicingBusinessProvider);
    return SmallBusinessNotice(
      exempt: ref.watch(businessNoVatProvider)?.exempt ?? false,
      country: business.country,
      currency: business.currency,
    );
  }
}

/// The banners under each other with the way to the guide beside them; nothing at all without a banner.
class _Notices extends StatelessWidget {
  const _Notices(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.sm, children: children),
          ),
          HelpDot(context.l10n.smallBusinessHelpTitle, anchor: MoneyHelpAnchor.moneyVatSmallBusinessLimit),
        ],
      ),
    );
  }
}

/// Says once that only the till's sales took the turnover past a limit, and on which day. Whoever manages the billing confirms
/// it for the business; until then everybody who sees the finances reads it.
class _TillNews extends ConsumerWidget {
  const _TillNews({required this.news, required this.country, required this.currency});

  final List<SmallBusinessAlert> news;
  final String country;
  final String currency;

  /// Keeps that the limits of [news] have been read, and reads the turnover again.
  Future<void> _confirm(BuildContext context, WidgetRef ref) => runGuarded(
    context,
    domain: 'money',
    message: 'confirming what the till changed for the small-business limit failed',
    action: () async {
      final reader = ref.read(smallBusinessTurnoverReaderProvider);
      final workspaceId = ref.read(invoicingBusinessProvider).id;
      for (final n in news) {
        await reader.tellTill((workspaceId: workspaceId, country: country, currency: currency, year: n.year.year), n.limit.key);
      }
      if (context.mounted) unawaited(savedTo(ref, const ['small_business_till_told']));
    },
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(currency);
    // one sentence for the business: the highest limit passed says it for the lower ones
    final first = news.reduce((a, b) => b.limit.limitMinor > a.limit.limitMinor ? b : a).limit;
    final confirms = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageBilling);
    return InlineBanner(
      key: const ValueKey('small-business-till-news'),
      icon: Icons.point_of_sale_outlined,
      text: l10n.smallBusinessTillNews(money.formatMinor(first.limitMinor), format.calendarDay(first.passedOn!)),
      severity: InlineBannerSeverity.info,
      actionLabel: confirms ? l10n.smallBusinessTillNewsRead : null,
      actionKey: const ValueKey('small-business-till-news-read'),
      onAction: confirms ? () => unawaited(_confirm(context, ref)) : null,
    );
  }
}
