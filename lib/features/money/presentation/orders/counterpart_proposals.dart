// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What linked businesses have sent or ask to change and nobody has answered, on top of the list of orders it will add to: quotes and
// orders of suppliers over the purchase orders, orders of customers over the sales orders.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/counterpart.dart';
import '../../providers/counterpart_providers.dart';
import '../screens/money_view_data.dart';
import '../widgets/billing_party_link_texts.dart';
import 'counterpart_proposal_sheet.dart';

/// The most of the page the proposals take before they scroll by themselves: the orders below stay in sight.
// content-fit: a share of the page's height
const double _mostOfPage = 0.4;

/// [child], the list of orders of one [side], with the proposals that wait above it.
class CounterpartProposals extends StatelessWidget {
  /// The proposals [workspaceId] received as [side], above [child].
  const CounterpartProposals({required this.workspaceId, required this.side, required this.child, super.key});

  final String workspaceId;
  final CounterpartSide side;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, page) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: page.maxHeight * _mostOfPage),
          child: _Waiting(workspaceId: workspaceId, side: side),
        ),
        Expanded(child: child),
      ],
    ),
  );
}

/// The proposals and the changes themselves; nothing without the feature, without the right to answer, or while none waits.
class _Waiting extends ConsumerWidget {
  const _Waiting({required this.workspaceId, required this.side});

  final String workspaceId;
  final CounterpartSide side;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // the right the order it becomes is written with; the server asks for the same one
    final right = side == CounterpartSide.buyer ? 'managePurchases' : 'issueInvoices';
    if (!MoneyViewData.gates(ref).linkedOrdersOn || !MoneyViewData.purchasePermissionNames(ref).contains(right)) {
      return const SizedBox.shrink();
    }
    final read = ref.watch(counterpartsProvider(workspaceId));
    final rows = [
      for (final r in read.settled ?? const <Counterpart>[]) // empty-ok: a failed read is said below
        if (r.side == side && (r.canAnswer || _changed(r) != null)) r,
    ];
    if (read case AsyncError(:final error) when rows.isEmpty) {
      return SingleChildScrollView(
        padding: AppSpacing.mdAll,
        child: ReadFailureBanner(
          error: error,
          retryKey: const ValueKey('counterpart-proposals-retry'),
          onRetry: () => ref.invalidate(counterpartsProvider(workspaceId)),
        ),
      );
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    return SingleChildScrollView(
      key: const ValueKey('counterpart-proposals'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.md, top: AppSpacing.md, right: AppSpacing.md),
            child: Row(
              children: [
                Expanded(child: Text(l10n.counterpartProposalsTitle, style: Theme.of(context).textTheme.titleSmall)),
                HelpDot(l10n.counterpartProposalsTitle, anchor: MoneyHelpAnchor.moneyOrdersReceived),
              ],
            ),
          ),
          for (final r in rows)
            if (_changed(r) case final document?)
              ListTile(
                key: ValueKey('counterpart-change-${r.id}'),
                title: Text(factLine(l10n, [filmedName(ref, r.partnerId ?? r.id, r.partner), r.sync?.mine.terms?.reference ?? r.terms.reference])),
                subtitle: Text(_asked(context, r, filmedName(ref, r.partnerId ?? r.id, r.partner))),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => unawaited(context.push(document)),
              )
            else
              ListTile(
                key: ValueKey('counterpart-proposal-${r.id}'),
                title: Text(factLine(l10n, [filmedName(ref, r.id, r.partner), r.terms.reference])),
                subtitle: Text(_facts(context, r)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showCounterpartProposal(context, workspaceId: workspaceId, proposal: r),
              ),
        ],
      ),
    );
  }

  /// The page of the own document on which a change of [r] waits for an answer; null while none does.
  String? _changed(Counterpart r) => r.sync?.toAnswer == null
      ? null
      : switch (side) {
          CounterpartSide.buyer => switch (r.documents[CounterpartKind.purchaseOrder]) {
            final id? => Routes.purchaseOrder(id),
            null => null,
          },
          CounterpartSide.seller => switch (r.documents[CounterpartKind.salesOrder]) {
            final id? => Routes.moneyOrder(id),
            null => null,
          },
        };

  /// What the business called [name] asks of the order [r].
  String _asked(BuildContext context, Counterpart r, String name) =>
      r.sync?.toAnswer?.kind == CounterpartAskKind.cancel
      ? context.l10n.counterpartAsksCancel(name)
      : context.l10n.counterpartSyncAsksUs(name);

  /// The net total of [r] and the day it is wanted by.
  String _facts(BuildContext context, Counterpart r) {
    final (l10n, format) = (context.l10n, appFormatOf(context));
    return factLine(l10n, [
      l10n.counterpartNet(format.moneyIn(r.terms.currency).formatMinor(r.terms.netCents)),
      if (r.terms.wantedOn case final day?) l10n.orderWantedBy(format.dates(DateShape.date).format(day)),
    ]);
  }
}
