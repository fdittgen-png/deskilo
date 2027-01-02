// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of an order between this business and one on another server: where it stands, why somebody has to look at it, why
// a line cannot be told, and what was chosen for it. "Received" is never said as if it meant accepted.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/country_names.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../core/ui/labeled_rows.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/receivables.dart' show InvoiceStatusKind;
import '../../application/remote_order_commands.dart' show orderEmailUnderWay;
import '../../providers/remote_order_providers.dart';
import '../invoicing/invoicing_words.dart' show statusToneOf;
import '../screens/money_view_data.dart';
import 'connect_business.dart' show otherServersOn;
import 'remote_link_words.dart';

/// Where the goods go, in one line; empty when nothing of the address was sent.
String remoteDeliveryText(BuildContext context, RemoteDelivery to) => [
  to.name,
  to.street,
  [to.postalCode, to.city].where((part) => part.isNotEmpty).join(' '),
  if (to.country.isNotEmpty) localizedCountryName(context.l10n, to.country),
].where((part) => part.isNotEmpty).join(', ');

/// Whether this person reads the orders with other servers of one side, by its [right]. The page of an order asks for no more:
/// what is under way is answered or taken back there after the function was switched off as well.
bool mayReadRemoteOrders(WidgetRef ref, String right) => MoneyViewData.purchasePermissionNames(ref).contains(right);

/// Where [state] is, in two or three words.
String _stateText(AppLocalizations l10n, RemoteOrderState state) => switch (state) {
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
String _checkText(AppLocalizations l10n, RemoteOrderCheck reason) => switch (reason) {
  RemoteOrderCheck.termsDiffer => l10n.otherOrderCheckTerms,
  RemoteOrderCheck.answerDoesNotFit => l10n.otherOrderCheckAnswer,
  RemoteOrderCheck.linkEnded => l10n.otherOrderCheckEnded,
  RemoteOrderCheck.cancelledHere => l10n.otherOrderCheckCancelled,
  RemoteOrderCheck.notAvailable => l10n.otherOrderCheckNotTaken,
  RemoteOrderCheck.currencyDiffers => l10n.otherOrderCheckCurrency,
  RemoteOrderCheck.tooManyLines => l10n.otherOrderCheckLines,
  RemoteOrderCheck.orderRefused => l10n.otherOrderCheckRefused,
  RemoteOrderCheck.enoughOpenOrders => l10n.otherOrderCheckEnough,
  RemoteOrderCheck.liveWithTest => l10n.otherOrderCheckTest,
  RemoteOrderCheck.unknown => l10n.otherOrderCheckMessage,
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
  CommandRefused(:final refusal) when orderEmailUnderWay(refusal) => l10n.otherOrderEmailUnderWay,
  _ => remoteLinkProblem(l10n, outcome),
};

/// The tone of a [state]: it waits for somebody, it is done, or a person has to look.
StatusTone _toneOf(RemoteOrderState state) => switch (state) {
  RemoteOrderState.confirmed => statusToneOf(InvoiceStatusKind.paid),
  RemoteOrderState.withdrawn => StatusTone.neutral,
  RemoteOrderState.declined || RemoteOrderState.check || RemoteOrderState.unknown || RemoteOrderState.open => StatusTone.warn,
  RemoteOrderState.sending || RemoteOrderState.received || RemoteOrderState.withdrawing => StatusTone.info,
};

/// The orders with other servers of the [documents] a list of [workspaceId] shows; none without the function or the [right], and
/// none while they are not read: a list says the state it knows, and the page of an order says a read that failed.
List<RemoteOrder> remoteOrdersListed(WidgetRef ref, String workspaceId, String right, Iterable<String> documents) =>
    documents.isNotEmpty && otherServersOn(ref) && mayReadRemoteOrders(ref, right)
    ? ref.watch(remoteOrdersOfDocumentsProvider(RemoteOrderDocuments(workspaceId, documents))).settled ??
          const <RemoteOrder>[] // empty-ok: as above
    : const <RemoteOrder>[];

/// Whether the sales order [orderId] waits for an answer to another server. It is then confirmed or declined there, so the
/// page does not offer its usual confirming and discarding beside it, which the server refuses.
bool remoteSaleOpen(WidgetRef ref, String workspaceId, String orderId) =>
    mayReadRemoteOrders(ref, remoteSaleRight) &&
    // empty-ok: a read that failed is said by the part of the page itself
    ref.watch(remoteOrderProvider((workspaceId: workspaceId, documentId: orderId))).settled?.state == RemoteOrderState.open;

/// The right the supplier's side needs; the server asks for the same one.
const remoteSaleRight = 'issueInvoices';

/// In a list of orders: where an order stands with the other server.
class RemoteOrderChip extends StatelessWidget {
  const RemoteOrderChip({super.key, required this.order});

  final RemoteOrder order;

  @override
  Widget build(BuildContext context) => _stateChip(context.l10n, order);
}

/// The pill itself, which a table measures: it reads a [StatusChip] and no widget around it.
StatusChip _stateChip(AppLocalizations l10n, RemoteOrder order) => StatusChip(
  key: ValueKey('remote-order-chip-${order.documentId}'),
  label: _stateText(l10n, order.state),
  tone: _toneOf(order.state),
);

/// The column of a list of orders with the state of each at another server; [orderOf] finds the order of a row. Where the
/// room is short it goes before the order's own state, its customer and what is to pay, and the row's menu says it.
RecordColumn<T> remoteOrderColumn<T>(
  AppLocalizations l10n,
  RemoteOrder? Function(T row) orderOf, {
  // a list its server sorts knows nothing of the other servers
  bool sorts = true,
}) => RecordColumn(
  id: 'other-server',
  label: l10n.backendServerTitle,
  kind: RecordColumnKind.state,
  rank: 3,
  staysBeside: false,
  flex: 3,
  sortKey: sorts ? (row) => orderOf(row)?.state.index ?? -1 : null,
  cell: (_, row) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: switch (orderOf(row)) {
      final order? => _stateChip(l10n, order),
      null => const SizedBox.shrink(),
    },
  ),
);

/// Where [order] stands and since when, read out when it changes; under it the reason to look at it, where there is one.
class RemoteOrderStanding extends StatelessWidget {
  const RemoteOrderStanding({super.key, required this.order});

  final RemoteOrder order;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = order.state == RemoteOrderState.declined && order.declinedBecause.isNotEmpty
        ? l10n.otherOrderDeclinedBecause(order.declinedBecause)
        : _stateText(l10n, order.state);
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
          Text(_checkText(l10n, reason), key: const ValueKey('remote-order-check')),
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
