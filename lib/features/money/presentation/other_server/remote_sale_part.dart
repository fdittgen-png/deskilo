// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sales order that came from a business on another server, on the page of the order: who sent it and when, the lines somebody
// has to choose an item for, and the answer: confirm exactly what was asked, or decline with a reason the buyer reads.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/privacy/recording_banner.dart' show refusedWhileRecording;
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../application/remote_order_commands.dart';
import '../../domain/customer_order.dart';
import '../../providers/remote_order_providers.dart';
import '../orders/order_text.dart';
import '../standalone/line_asks.dart';
import 'connect_business.dart' show otherServersOn;
import 'remote_line_sheet.dart';
import 'remote_link_words.dart';
import 'remote_order_words.dart';

/// The field with the reason for declining.
const _reason = 'reason';

/// What stands between a sales order and the server of its buyer. Nothing on an order that came another way.
class RemoteSalePart extends ConsumerStatefulWidget {
  const RemoteSalePart({super.key, required this.workspaceId, required this.orderId, this.draft});

  final String workspaceId;
  final String orderId;

  /// The draft of the order: what it still lacks before any sales order can be confirmed is said first.
  final OrderRevision? draft;

  @override
  ConsumerState<RemoteSalePart> createState() => _RemoteSalePartState();
}

/// Holds the requests whose answer is not known, and what the last step was refused for.
class _RemoteSalePartState extends ConsumerState<RemoteSalePart> {
  bool _busy = false;
  String? _problem;

  /// The requests under way; each stays the same until the server answered it.
  String? _confirming, _declining;

  ({String workspaceId, String documentId}) get _key => (workspaceId: widget.workspaceId, documentId: widget.orderId);

  /// Does [act], reads the order again and says what was refused.
  Future<CommandOutcome<void>> _run(Future<CommandOutcome<void>> Function(RemoteOrderCommands commands) act) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final saves = SavedTables(ref, remoteSaleTables);
    final outcome = await act(ref.read(remoteOrderCommandProvider));
    await saves.readAgain();
    if (!mounted) return outcome;
    setState(() {
      _busy = false;
      _problem = remoteOrderProblem(context.l10n, outcome);
    });
    return outcome;
  }

  /// Confirms exactly the terms of [order], or says what the draft still lacks.
  Future<void> _confirm(RemoteOrder order) async {
    if (refusedWhileRecording(context, ref)) return;
    final l10n = context.l10n;
    final missing = widget.draft?.missing ?? const <String>[]; // empty-ok: without a draft nothing is lacking in it
    if (missing.isNotEmpty) {
      setState(
        () => _problem =
            missingSaid(l10n, missing, l10n.orderNotConfirmedMissing) ??
            orderRefusalText(l10n, OrderRefusal(OrderRefusalKind.incomplete, missing: missing)),
      );
      return;
    }
    final request = _confirming ??= newRequestId();
    final outcome = await _run((c) => c.confirm(widget.orderId, order.fingerprint, request));
    if (outcome is! CommandUnreached<void>) _confirming = null;
  }

  /// Asks for the reason and declines. The draft is gone then, so the page is left for the list.
  Future<void> _decline() async {
    if (refusedWhileRecording(context, ref)) return;
    final l10n = context.l10n;
    final saves = SavedTables(ref, remoteSaleTables);
    final reason = FormControllers();
    final declined = await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: l10n.otherOrderDecline,
        submitLabel: l10n.otherOrderDecline,
        submitKey: const ValueKey('remote-order-decline-confirm'),
        onDispose: reason.dispose,
        validate: () => reason.values[_reason]!.trim().isEmpty ? {_reason: l10n.otherOrderDeclineMissing} : const {},
        onSubmit: () async {
          // filming may have begun with the form open
          if (ref.read(recordingPrivacyProvider)) return l10n.recordingPrivacyWriteRefused;
          final outcome = await ref
              .read(remoteOrderCommandProvider)
              .decline(widget.orderId, reason.values[_reason]!, _declining ??= newRequestId());
          if (outcome is! CommandUnreached<void>) _declining = null;
          return remoteOrderProblem(l10n, outcome);
        },
        builder: (context, refresh) => [
          Text(l10n.otherOrderDeclineHint),
          const FormGap.small(),
          AppTextField(
            key: const ValueKey('remote-order-decline-reason'),
            controller: reason[_reason],
            fieldKey: _reason,
            label: l10n.otherOrderDeclineReason,
            maxLength: remoteDeclineMax,
            maxLines: 3,
          ),
        ],
      ),
    );
    if (declined && mounted) GoRouter.maybeOf(context)?.go(Routes.moneyOrders);
    unawaited(saves.refresh());
  }

  @override
  Widget build(BuildContext context) {
    if (!mayReadRemoteOrders(ref, remoteSaleRight)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final read = ref.watch(remoteOrderProvider(_key)).settledRead;
    if (read.error case final error?) {
      // without the function there is hardly ever such an order, and its page is not to speak of one
      if (!otherServersOn(ref)) return const SizedBox.shrink();
      return ReadFailureBanner(
        error: error,
        retryKey: const ValueKey('remote-order-retry'),
        onRetry: () => ref.invalidate(remoteOrderProvider(_key)),
        refusal: knownRefusalText(l10n, error),
      );
    }
    final order = read.value;
    if (order == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: KitCard(
        key: const ValueKey('remote-sale-part'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.otherOrderFrom(order.business, appFormatOf(context).dateTime(order.sentAt)),
              key: const ValueKey('remote-order-from'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            if (order.delivery case final to?)
              if (remoteDeliveryText(context, to) case final said when said.isNotEmpty)
                Text(l10n.otherOrderDeliverTo(said), key: const ValueKey('remote-order-delivery')),
            if (order.state == RemoteOrderState.open) ..._answer(order) else RemoteOrderStanding(order: order),
            if (order.waitsForMove) PartnerMovedNote(order.business),
            if (order.state == RemoteOrderState.confirmed) RemoteOrderChoices(order: order),
            if (order.reason != null && !order.seen)
              RemoteOrderButtons([
                OutlinedButton(
                  key: const ValueKey('remote-order-seen'),
                  onPressed: _busy ? null : () => _run((c) => c.seen(order.id)),
                  child: Text(l10n.otherOrderSeen),
                ),
              ]),
            if (_problem case final problem?) RemoteLinkProblem(problem, key: const ValueKey('remote-order-problem')),
          ],
        ),
      ),
    );
  }

  /// The marked lines of the open [order], how many still need a choice, and the two answers.
  List<Widget> _answer(RemoteOrder order) {
    final l10n = context.l10n;
    final open = order.openLines.length;
    return [
      for (final line in order.lines)
        if (line.doubts.isNotEmpty) ..._marked(line),
      if (open > 0) ...[
        const FormGap.small(),
        Text(l10n.otherOrderLinesOpen(open), key: const ValueKey('remote-order-lines-open')),
      ],
      RemoteOrderButtons([
        if (open == 0)
          FilledButton(
            key: const ValueKey('remote-order-confirm'),
            onPressed: _busy ? null : () => _confirm(order),
            child: Text(l10n.otherOrderConfirm),
          ),
        OutlinedButton(
          key: const ValueKey('remote-order-decline'),
          onPressed: _busy ? null : _decline,
          child: Text(l10n.otherOrderDecline),
        ),
      ]),
    ];
  }

  /// A [line] that cannot be told: why, or what was chosen for it, and the way to choose.
  List<Widget> _marked(RemoteOrderLine line) {
    final l10n = context.l10n;
    return [
      const FormGap.small(),
      if (line.choice != null)
        Text(remoteChoiceText(l10n, line))
      else ...[
        Text(line.description, style: Theme.of(context).textTheme.titleSmall),
        for (final doubt in line.doubts) Text(remoteLineDoubtText(l10n, doubt)),
      ],
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: ValueKey('remote-line-choose-${line.id}'),
          onPressed: _busy
              ? null
              : () => showRemoteLineSheet(context, workspaceId: widget.workspaceId, salesOrderId: widget.orderId, lineId: line.id),
          child: Text(l10n.otherOrderChoose),
        ),
      ),
    ];
  }
}
