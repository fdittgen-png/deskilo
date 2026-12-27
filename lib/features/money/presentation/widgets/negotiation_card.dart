// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/feature_sheets.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/read_only_chip.dart';
import '../../../events/presentation/widgets/waiting_request.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/price_negotiation.dart';
import '../../providers/money_providers.dart';
import 'price_negotiation_sheet.dart';

/// #739 — the member's own prices against the workspace tariff, on the
/// Documents face: what everyone pays, what I pay, since when — and who
/// can see this (the GDPR sheet, with the log of who did).
class NegotiationCard extends ConsumerWidget {
  const NegotiationCard({
    super.key,
    required this.memberId,
    required this.currency,
  });

  final String memberId;
  final MoneyFormat currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final async = ref.watch(priceNegotiationProvider(memberId));
    final value = async.value;
    if (value == null) return const SizedBox.shrink();
    final deal = value.active;
    final pending = value.pending;
    // #3680 — the deal's prices against the items as read, never hidden.
    final standIn = readsStandIn(ref, [servicesProvider, packagesProvider], settled: true);
    if (standIn != null) return standIn;
    final services = ref.watch(servicesProvider).requireValue;
    final packages = ref.watch(packagesProvider).requireValue;
    final monthFormat = appFormatOf(context).dates(DateShape.monthYear);

    final defaultLabel = l10n.negotiationDefaultColumn;
    final mineLabel = l10n.negotiationMineColumn;
    bool compact(BoxConstraints c) => c.maxWidth < 480 || // content-fit: two prices side by side
        MediaQuery.textScalerOf(context).scale(100) > 130;
    Widget row(String label, String defaults, String? mine, {Key? key}) {
      final tariff = Text(defaults, textAlign: TextAlign.end,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: mine != null ? theme.colorScheme.onSurfaceVariant : null,
          decoration: mine != null ? TextDecoration.lineThrough : null,
        ));
      final personal = Text(mine ?? '—', textAlign: TextAlign.end,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: mine != null ? FontWeight.bold : null,
          color: mine != null ? theme.colorScheme.primary : null,
        ));
      return
        Padding(
          key: key,
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: LayoutBuilder(builder: (context, constraints) {
            if (compact(constraints)) {
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: theme.textTheme.titleSmall),
                const SizedBox(height: AppSpacing.xs),
                Row(children: [Expanded(child: Text(defaultLabel, style: theme.textTheme.labelSmall)), tariff]),
                Row(children: [Expanded(child: Text(mineLabel, style: theme.textTheme.labelSmall)), personal]),
              ]);
            }
            return Row(children: [
            Expanded(flex: 3, child: Text(label)),
            Expanded(flex: 2, child: tariff),
            Expanded(flex: 2, child: personal),
          ]);
          }),
        );
    }

    return Card(
      key: const ValueKey('negotiation-card'),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const Icon(Icons.handshake_outlined),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  l10n.negotiationCardTitle,
                  style: theme.textTheme.titleMedium,
                ),
              ),
            ]),
              if (pending != null)
                Align(alignment: Alignment.centerLeft, child:
                ReadOnlyChip(
                  key: const ValueKey('negotiation-pending'),
                  label: l10n.negotiationPendingBadge,
                  compact: true,
                )),
            const SizedBox(height: AppSpacing.xs),
            Text(
              deal != null
                  ? l10n.negotiationActiveSince(monthFormat.format(deal.validFrom))
                  : pending != null ? l10n.negotiationPending : l10n.negotiationOnTariff,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            WaitingPriceDeal(memberId: memberId, currency: currency, proposed: pending != null),
            _NextDeal(value.next), const SizedBox(height: AppSpacing.sm),
            LayoutBuilder(builder: (context, constraints) => compact(constraints)
                ? const SizedBox.shrink() : Row(children: [
              const Expanded(flex: 3, child: SizedBox()),
              Expanded(
                flex: 2,
                child: Text(defaultLabel,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelSmall),
              ),
              Expanded(
                flex: 2,
                child: Text(mineLabel,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelSmall),
              ),
            ])),
            if (deal?.subscriptionPct != null)
              row(
                l10n.negotiationOccupation,
                _occupation(appFormatOf(context), deal!.previousSubscriptionPct),
                _occupation(appFormatOf(context), deal.subscriptionPct),
                key: const ValueKey('negotiation-row-occupation'),
              ),
            row(
              l10n.negotiationFee,
              currency.formatMinor(value.defaultFeeCents),
              deal?.feeCents == null
                  ? null
                  : currency.formatMinor(deal!.feeCents!),
              key: const ValueKey('negotiation-row-fee'),
            ),
            row(
              l10n.negotiationOverage,
              currency.formatMinor(value.defaultOverageFeeCents),
              deal?.overageFeeCents == null
                  ? null
                  : currency.formatMinor(deal!.overageFeeCents!),
              key: const ValueKey('negotiation-row-overage'),
            ),
            row(
              l10n.negotiationDiscount,
              appFormatOf(context).ratePercent(0),
              deal?.discountPercent == null
                  ? null
                  : appFormatOf(context).ratePercent(deal!.discountPercent!),
              key: const ValueKey('negotiation-row-discount'),
            ),
            // #744 — negotiated items against the catalogue.
            for (final item in services)
              if (deal?.itemPrice('services', item.id) != null)
                row(
                  item.name,
                  currency.formatMinor(item.priceCents),
                  currency.formatMinor(deal!.itemPrice('services', item.id)!),
                  key: ValueKey('negotiation-item-${item.id}'),
                ),
            for (final pkg in packages)
              if (deal?.itemPrice('packages', pkg.id) != null)
                row(
                  pkg.name,
                  currency.formatMinor(pkg.priceCents),
                  currency.formatMinor(deal!.itemPrice('packages', pkg.id)!),
                  key: ValueKey('negotiation-item-${pkg.id}'),
                ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: const ValueKey('negotiation-who-can-see'),
                onPressed: () =>
                    openFeatureSheet(context, ref, FeatureSheet.dataAccess),
                icon: const Icon(Icons.shield_outlined, size: 18),
                label: Text(l10n.negotiationWhoCanSee),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _occupation(AppFormat f, int? p) => p == null ? '—' : f.ratePercent(p);
}

/// The member sheet's entry (#739): only an owner or a finance admin,
/// never for oneself, only while the feature is on.
class MemberNegotiationTile extends ConsumerWidget {
  const MemberNegotiationTile({
    super.key,
    required this.memberId,
    required this.memberName,
    required this.isOwner,
  });

  final String memberId;
  final String memberName;
  final bool isOwner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final on = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.priceNegotiations);
    final me = ref.watch(myMemberProvider).value;
    // #749 — manage opens the proposal; view alone opens it read-only.
    final perms = ref.watch(myPermissionsProvider);
    final canManage =
        isOwner || perms.contains(WorkspacePermission.manageNegotiations);
    final canView =
        canManage || perms.contains(WorkspacePermission.viewNegotiations);
    if (!on || !canView || me == null || me.id == memberId) {
      return const SizedBox.shrink();
    }
    return ListTile(
      key: ValueKey('member-negotiation-$memberId'),
      leading: const Icon(Icons.handshake_outlined),
      title: Text(l10n.negotiationProposeTitle),
      subtitle: canManage
          ? null
          : Text(l10n.negotiationReadOnly),
      // #1182 — its two siblings in the Billing card are `_ManageTile`s,
      // which carry one. Three rows that open a sheet, one affordance.
      trailing: const Icon(Icons.chevron_right),
      onTap: () async {
        final currency = appFormatOf(context).moneyIn(ref.read(currentWorkspaceProvider).value?.currencyCode);
        await showPriceNegotiationSheet(
          context,
          ref,
          member: (id: memberId, name: memberName),
          waitingDeal: (onDone) => WaitingPriceDeal(memberId: memberId, currency: currency, onDone: onDone),
          currency: currency,
          readOnly: !canManage,
        );
      },
    );
  }
}

/// The line that says when the confirmed deal [deal] begins, below the one that holds this month; nothing without one.
class _NextDeal extends StatelessWidget {
  const _NextDeal(this.deal);

  final NegotiationDeal? deal;

  @override
  Widget build(BuildContext context) {
    final next = deal;
    if (next == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final month = appFormatOf(context).dates(DateShape.monthYear).format(next.validFrom);
    return Text(
      context.l10n.negotiationNextFrom(month),
      key: const ValueKey('negotiation-next'),
      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
    );
  }
}
