// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import '../../domain/own_price_groups.dart';
import '../../providers/money_providers.dart';
import '../../providers/own_prices_provider.dart';
import '../report_strings_l10n.dart';
import 'own_price_list.dart';
import 'price_negotiation_sheet.dart';

/// #739 — the member's own prices on the Documents face: what is owed every
/// month, what is paid only when used and what is included, since when — and
/// who can see this (the GDPR sheet, with the log of who did). The rows are
/// those of the agreement.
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
    // #3680 — the prices as read, never the catalogue in place of a deal that did not answer.
    final read = ref.watch(agreementFactsProvider(memberId));
    final standIn = ReadsAnswer.settled([read]).standIn(onRetry: () => askOwnPricesAgain(ref));
    if (standIn != null) return standIn;
    final facts = read.requireValue;
    final groups = ownPriceGroups(reportStringsFor(context), facts);
    final pending = ref.watch(priceNegotiationProvider(memberId)).value?.pending;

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
              facts.prices.agreed
                  ? groups.from
                  : pending != null ? l10n.negotiationPending : l10n.negotiationOnTariff,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            WaitingPriceDeal(memberId: memberId, currency: currency, proposed: pending != null),
            OwnPriceList(groups),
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
