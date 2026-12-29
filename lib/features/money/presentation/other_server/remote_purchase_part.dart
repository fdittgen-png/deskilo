// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A purchase order and its supplier's server, on the page of the order: the first way to send a draft, where the order stands
// after that, taking it back while nobody confirmed it, and what the supplier chose. E-mail stays the second way.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/remote_order_commands.dart';
import '../../domain/purchase.dart' show purchaseManagePermission;
import '../../domain/purchase_order.dart';
import '../../providers/agreed_articles_provider.dart' show agreedArticlesProvider;
import '../../providers/remote_link_providers.dart';
import '../../providers/remote_order_providers.dart';
import '../widgets/remember_agreed_articles.dart';
import 'connect_business.dart' show otherServersOn;
import 'remote_link_words.dart';
import 'remote_order_words.dart';

/// Asks once whether the order goes back, and says that [business] may confirm it first; true when the person wants it.
Future<bool> _askTakeBack(BuildContext context, String business) async {
  final l10n = context.l10n;
  final sure = await showAppDialog<bool>(
    context: context,
    builder: (ask) => AlertDialog(
      key: const ValueKey('remote-order-back-ask'),
      title: Text(l10n.otherOrderTakeBack),
      content: Text(l10n.otherOrderTakeBackAsk(business)),
      actions: [
        TextButton(
          key: const ValueKey('remote-order-back-cancel'),
          onPressed: () => Navigator.of(ask).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('remote-order-back-confirm'),
          onPressed: () => Navigator.of(ask).pop(true),
          child: Text(l10n.otherOrderTakeBack),
        ),
      ],
    ),
  );
  return sure ?? false;
}

/// What stands between [order] and its supplier's server. Nothing when the supplier has none and the order never went to one.
class RemotePurchasePart extends ConsumerStatefulWidget {
  const RemotePurchasePart({super.key, required this.workspaceId, required this.order});

  final String workspaceId;
  final PurchaseOrder order;

  @override
  ConsumerState<RemotePurchasePart> createState() => _RemotePurchasePartState();
}

/// Holds the request of a sending whose answer is not known, and what the last step was refused for.
class _RemotePurchasePartState extends ConsumerState<RemotePurchasePart> {
  bool _busy = false;
  String? _problem;

  /// The request that is under way. It stays the same until the server answered, so that a second tap sends nothing twice.
  String? _request;

  ({String workspaceId, String documentId}) get _key => (workspaceId: widget.workspaceId, documentId: widget.order.id);

  /// Does [act], reads the order again and says what was refused; true when it was done.
  Future<bool> _run(Future<CommandOutcome<void>> Function(RemoteOrderCommands commands) act) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final saves = SavedTables(ref, remotePurchaseTables);
    final outcome = await act(ref.read(remoteOrderCommandProvider));
    if (outcome is! CommandUnreached<void>) _request = null;
    await saves.readAgain();
    if (!mounted) return false;
    setState(() {
      _busy = false;
      _problem = remoteOrderProblem(context.l10n, outcome);
    });
    return outcome is CommandDone<void>;
  }

  /// Sends the draft; what it orders is remembered as with every other way to send.
  Future<void> _send() async {
    final request = _request ??= newRequestId();
    if (!await _run((c) => c.send(widget.order.id, request)) || !mounted) return;
    final missed = await ref.read(agreedArticlesProvider.notifier).remember(widget.workspaceId, widget.order.id);
    if (mounted) tellNotRemembered(context, missed);
  }

  /// Asks, and takes the order back.
  Future<void> _takeBack(String business) async {
    if (await _askTakeBack(context, business) && mounted) await _run((c) => c.withdraw(widget.order.id));
  }

  /// Says that the order waits because the supplier has moved: the one under way in [round], or the one that [link] would carry.
  Widget? _movedNote(RemoteOrder? round, RemoteLink? link) => switch ((round, link)) {
    (final under?, _) when under.waitsForMove => PartnerMovedNote(under.business),
    (_, final way?) when way.movedTo != null => PartnerMovedNote(way.business.name ?? way.business.serverName),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    if (!mayReadRemoteOrders(ref, purchaseManagePermission)) return const SizedBox.shrink();
    final l10n = context.l10n;
    final read = ref.watch(remoteOrderProvider(_key)).settledRead;
    final linksRead = ref.watch(remoteLinksProvider(widget.workspaceId));
    final on = otherServersOn(ref);
    if (read.error ?? linksRead.error case final error?) {
      // without the function there is hardly ever such an order, and its page is not to speak of one
      if (!on) return const SizedBox.shrink();
      return ReadFailureBanner(
        error: error,
        retryKey: const ValueKey('remote-order-retry'),
        onRetry: () => ref
          ..invalidate(remoteOrderProvider(_key))
          ..invalidate(remoteLinksProvider(widget.workspaceId)),
        refusal: knownRefusalText(l10n, error),
      );
    }
    if (!read.hasValue || !linksRead.hasValue) return const SizedBox.shrink();
    final draft = widget.order.state == PurchaseOrderState.draft;
    final last = read.value;
    // declined or taken back, and sent another way since: that round says nothing of the order any more
    final round = last != null && last.isOver && !draft ? null : last;
    final link = linksRead.requireValue.linkOf(widget.order.supplierId);
    final sending = draft && (round == null || round.canSendAgain);
    final children = [
      if (round != null) ..._round(round, draft: draft),
      if (on && sending && link != null) ..._way(link),
      ?_movedNote(round, on && sending ? link : null),
      if (_problem case final problem?) RemoteLinkProblem(problem, key: const ValueKey('remote-order-problem')),
    ];
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        key: const ValueKey('remote-purchase-part'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  /// Where [round] stands and what the buyer can do about it.
  List<Widget> _round(RemoteOrder round, {required bool draft}) {
    final l10n = context.l10n;
    final business = round.business;
    return [
      RemoteOrderStanding(order: round),
      if (round.canTakeBack) Text(l10n.otherOrderNotAccepted, key: const ValueKey('remote-order-not-accepted')),
      if (draft && round.canSendAgain && otherServersOn(ref)) Text(l10n.otherOrderDraftAgain, key: const ValueKey('remote-order-draft-again')),
      if (round.state == RemoteOrderState.confirmed) RemoteOrderChoices(order: round),
      if (round.canTakeBack || (round.reason != null && !round.seen))
        RemoteOrderButtons([
          if (round.canTakeBack)
            OutlinedButton(
              key: const ValueKey('remote-order-back'),
              onPressed: _busy ? null : () => _takeBack(business),
              child: Text(l10n.otherOrderTakeBack),
            )
          else
            OutlinedButton(
              key: const ValueKey('remote-order-seen'),
              onPressed: _busy ? null : () => _run((c) => c.seen(round.id)),
              child: Text(l10n.otherOrderSeen),
            ),
        ]),
    ];
  }

  /// The way over [link], or why it is closed now; nothing over a connection that ended.
  List<Widget> _way(RemoteLink link) {
    final l10n = context.l10n;
    final business = link.business.name ?? link.business.serverName;
    return switch (link.state) {
      RemoteLinkState.active => [
        RemoteOrderButtons([
          FilledButton.icon(
            key: const ValueKey('remote-order-send'),
            onPressed: _busy ? null : _send,
            icon: const Icon(Icons.dns_outlined),
            label: Text(l10n.otherOrderSend),
          ),
        ]),
        Text(l10n.otherOrderSendHint(business)),
      ],
      RemoteLinkState.waitingUs || RemoteLinkState.waitingThem => [
        Text(l10n.otherOrderWayWaits(business), key: const ValueKey('remote-order-no-way')),
      ],
      RemoteLinkState.pausedUs || RemoteLinkState.pausedThem => [
        Text(l10n.otherOrderWayPaused(business), key: const ValueKey('remote-order-no-way')),
      ],
      RemoteLinkState.ended => const [],
    };
  }
}
