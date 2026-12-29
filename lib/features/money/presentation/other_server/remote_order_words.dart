// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of an order between this business and one on another server: where it stands, why somebody has to look at it, why
// a line cannot be told, and what was chosen for it. "Received" is never said as if it meant accepted.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/data/server_error.dart';
import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/receivables.dart' show InvoiceStatusKind;
import '../../providers/remote_order_providers.dart';
import '../invoicing/invoicing_words.dart' show statusToneOf;
import '../screens/money_view_data.dart';
import 'connect_business.dart' show otherServersOn;
import 'remote_link_words.dart';

/// Whether this person reads the orders with other servers of one side: the function is on, and they hold its [right].
bool mayReadRemoteOrders(WidgetRef ref, String right) =>
    otherServersOn(ref) && MoneyViewData.purchasePermissionNames(ref).contains(right);

/// Where [state] is, in two or three words.
String remoteOrderStateText(AppLocalizations l10n, RemoteOrderState state) => switch (state) {
  RemoteOrderState.sending => l10n.otherOrderSending,
  RemoteOrderState.received => l10n.otherOrderReceived,
  RemoteOrderState.confirmed => l10n.otherOrderConfirmed,
  RemoteOrderState.declined => l10n.otherOrderDeclined,
  RemoteOrderState.withdrawing => l10n.otherOrderWithdrawing,
  RemoteOrderState.withdrawn => l10n.otherOrderWithdrawn,
  RemoteOrderState.open => l10n.otherOrderOpen,
  RemoteOrderState.check || RemoteOrderState.unknown => l10n.otherOrderCheck,
};

/// Why somebody has to look at the order, and what they do next.
String remoteOrderCheckText(AppLocalizations l10n, RemoteOrderCheck reason) => switch (reason) {
  RemoteOrderCheck.termsDiffer => l10n.otherOrderCheckTerms,
  RemoteOrderCheck.answerDoesNotFit => l10n.otherOrderCheckAnswer,
  RemoteOrderCheck.linkEnded => l10n.otherOrderCheckEnded,
  RemoteOrderCheck.cancelledHere => l10n.otherOrderCheckCancelled,
  RemoteOrderCheck.notAvailable => l10n.otherOrderCheckNotTaken,
  RemoteOrderCheck.currencyDiffers => l10n.otherOrderCheckCurrency,
  RemoteOrderCheck.tooManyLines => l10n.otherOrderCheckLines,
  RemoteOrderCheck.orderRefused => l10n.otherOrderCheckRefused,
  RemoteOrderCheck.liveWithTest => l10n.otherOrderCheckTest,
  RemoteOrderCheck.notUnderstood => l10n.otherOrderCheckMessage,
};

/// Why a line cannot be told exactly.
String remoteLineDoubtText(AppLocalizations l10n, RemoteLineDoubt doubt) => switch (doubt) {
  RemoteLineDoubt.noItem => l10n.otherOrderDoubtNoItem,
  RemoteLineDoubt.severalItems => l10n.otherOrderDoubtSeveral,
  RemoteLineDoubt.variantMissing => l10n.otherOrderDoubtVariant,
  RemoteLineDoubt.unitUnknown => l10n.otherOrderDoubtUnit,
  RemoteLineDoubt.unknown => l10n.otherOrderDoubtOther,
};

/// Why [outcome] did not happen; null when it did. An e-mail of the same order without an outcome has its own way out.
String? remoteOrderProblem(AppLocalizations l10n, CommandOutcome<void> outcome) => switch (outcome) {
  CommandRefused(:final refusal)
      when serverErrorCode(refusal) == DkCode.dkr19 && (serverErrorDetails(refusal) ?? '').contains('"email"') =>
    l10n.otherOrderEmailUnderWay,
  _ => remoteLinkProblem(l10n, outcome),
};

/// The tone of a [state]: it waits for somebody, it is done, or a person has to look.
StatusTone _toneOf(RemoteOrderState state) => switch (state) {
  RemoteOrderState.confirmed => statusToneOf(InvoiceStatusKind.paid),
  RemoteOrderState.withdrawn => StatusTone.neutral,
  RemoteOrderState.declined || RemoteOrderState.check || RemoteOrderState.unknown || RemoteOrderState.open => StatusTone.warn,
  RemoteOrderState.sending || RemoteOrderState.received || RemoteOrderState.withdrawing => StatusTone.info,
};

/// In a list of orders: where the order [documentId] stands with the other server. Nothing where it never went to one, and
/// nothing without the function or the [right].
class RemoteOrderChip extends ConsumerWidget {
  const RemoteOrderChip({super.key, required this.workspaceId, required this.documentId, required this.right});

  final String workspaceId;
  final String documentId;
  final String right;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!mayReadRemoteOrders(ref, right)) return const SizedBox.shrink();
    // empty-ok: a list says the state it knows; the page of the order says a read that failed
    final order = remoteOrderOf(ref.watch(remoteOrdersProvider(workspaceId)).settled ?? const <RemoteOrder>[], documentId);
    if (order == null) return const SizedBox.shrink();
    return StatusChip(
      key: ValueKey('remote-order-chip-$documentId'),
      label: remoteOrderStateText(context.l10n, order.state),
      tone: _toneOf(order.state),
    );
  }
}

/// Where [order] stands and since when, read out when it changes; under it the reason to look at it, where there is one.
class RemoteOrderStanding extends StatelessWidget {
  const RemoteOrderStanding({super.key, required this.order});

  final RemoteOrder order;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = order.state == RemoteOrderState.declined && order.declinedBecause.isNotEmpty
        ? l10n.otherOrderDeclinedBecause(order.declinedBecause)
        : remoteOrderStateText(l10n, order.state);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            l10n.otherOrderStateAt(state, appFormatOf(context).dateTime(order.since)),
            key: const ValueKey('remote-order-state'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        if (order.reason case final reason?)
          Text(remoteOrderCheckText(l10n, reason), key: const ValueKey('remote-order-check')),
      ],
    );
  }
}

/// What the supplier chose for the lines that could not be told, one sentence for each.
class RemoteOrderChoices extends StatelessWidget {
  const RemoteOrderChoices({super.key, required this.order});

  final RemoteOrder order;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final chosen = order.chosenLines;
    if (chosen.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('remote-order-choices'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap.small(),
        SectionHeading(l10n.otherOrderChosenTitle),
        for (final line in chosen) Text(remoteChoiceText(l10n, line)),
      ],
    );
  }
}

/// What was chosen for [line], in words.
String remoteChoiceText(AppLocalizations l10n, RemoteOrderLine line) => switch (line.choice) {
  final choice? when !choice.asWritten => l10n.otherOrderChosenItem(line.description, choice.item),
  _ => l10n.otherOrderChosenWritten(line.description),
};

/// The buttons of an order, under each other when they do not fit beside each other.
class RemoteOrderButtons extends StatelessWidget {
  const RemoteOrderButtons(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm),
    child: Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: children),
  );
}
