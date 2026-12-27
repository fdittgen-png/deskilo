// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a quote, a sales order or a purchase order stands with the linked business it is for: not sent there, waiting,
// accepted, sent back, or its link ended. One state at a time, and at most one button for each business it can go to.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_party_link.dart';
import '../../domain/counterpart.dart';
import '../../domain/party_link.dart';
import '../../domain/purchase_order.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/counterpart_providers.dart';
import '../screens/money_view_data.dart';
import '../widgets/billing_party_link_texts.dart';
import 'counterpart_answer.dart';
import 'counterpart_proposal_sheet.dart';
import 'counterpart_sync_part.dart';

/// The card of one document. Nothing without the feature, without the right to write the document, or while its
/// customer or supplier is no linked business and it was never shared.
class CounterpartCard extends ConsumerStatefulWidget {
  /// The card of the document [documentId] of [kind], for the customer or supplier [partyId].
  const CounterpartCard({
    required this.workspaceId,
    required this.kind,
    required this.documentId,
    required this.partyId,
    required this.revision,
    this.draftOpen = false,
    this.purchase,
    super.key,
  });

  final String workspaceId;
  final CounterpartKind kind;
  final String documentId;
  final String partyId;

  /// The revision that can be sent now; null while the document is a draft or closed.
  final int? revision;

  /// Whether a draft of the document waits to be confirmed: a change that was accepted stands in it.
  final bool draftOpen;

  /// The purchase order the card stands on, which the buyer can ask to change; null on a document of the seller.
  final PurchaseOrder? purchase;

  @override
  ConsumerState<CounterpartCard> createState() => _CounterpartCardState();
}

/// Holds what the last answer said, and rests the button while one is on its way.
class _CounterpartCardState extends ConsumerState<CounterpartCard> {
  bool _busy = false;
  String? _said;

  /// The right the document is written with; the server asks for the same one.
  String get _right => widget.kind == CounterpartKind.purchaseOrder ? 'managePurchases' : 'issueInvoices';

  /// The names of the businesses the document's customer or supplier is linked with now, by their id.
  Map<String, String> _linked() {
    final links = widget.kind == CounterpartKind.purchaseOrder
        ? [
            for (final l in ref.watch(partyLinksProvider((widget.workspaceId, PartyLinkKind.supplier))).settled ?? const <PartyLink>[]) // empty-ok: without the links there is no business to send to, and the document is written as ever
              (party: l.subjectId, state: l.state, business: l.targetWorkspaceId, name: l.business),
          ]
        : [
            for (final l in ref.watch(billingPartyLinksProvider(widget.workspaceId)).settled ?? const <BillingPartyLink>[]) // empty-ok: as above
              (party: l.subjectId, state: l.state, business: l.targetWorkspaceId, name: l.business),
          ];
    return {
      for (final l in links)
        if (l.party == widget.partyId && l.state == BillingPartyLinkState.confirmed) l.business: l.name,
    };
  }

  /// The businesses the current revision can go to, with their names: the one it was sent to while its link stands; before
  /// it was sent to any, or once that link is gone, each linked one. What was accepted goes to nobody.
  Map<String, String> _reachable(Counterpart? row) {
    if (widget.revision == null || (row?.accepted ?? false)) return const {};
    final linked = _linked();
    final open = row == null || row.state == CounterpartState.ended || row.state == CounterpartState.refused;
    return {
      if (row?.partnerId case final id? when linked.containsKey(id))
        id: filmedName(ref, id, row!.partner)
      else if (open)
        for (final MapEntry(:key, :value) in linked.entries) key: filmedName(ref, key, value),
    };
  }

  /// Sends the document's current revision to the business [partnerId], says a refusal, and reads everything again.
  Future<void> _propose(String partnerId, int revision) async {
    setState(() {
      _busy = true;
      _said = null;
    });
    final outcome = await ref
        .read(counterpartCommandProvider)
        .propose(widget.workspaceId, widget.kind, widget.documentId, partnerId: partnerId, revision: revision);
    if (!mounted) return;
    unawaited(readCounterpartsAgain(ref));
    setState(() {
      _busy = false;
      _said = counterpartSaid(context.l10n, outcome);
    });
  }

  /// The section of the guide for what the card says of [row]: sending, or how the two documents of an order both have stand.
  String _guideOf(Counterpart? row) => switch (row?.sync?.state) {
    null || CounterpartSyncState.unknown => MoneyHelpAnchor.moneyOrdersLinked,
    CounterpartSyncState.diverged => MoneyHelpAnchor.moneyOrdersDiffer,
    _ => MoneyHelpAnchor.moneyOrdersChanges,
  };

  @override
  Widget build(BuildContext context) {
    if (!MoneyViewData.gates(ref).linkedOrdersOn ||
        !MoneyViewData.purchasePermissionNames(ref).contains(_right)) {
      return const SizedBox.shrink();
    }
    // shared orders that cannot be read are none here: the document is written as ever
    final rows = ref.watch(counterpartsProvider(widget.workspaceId)).settled;
    if (rows == null) return const SizedBox.shrink();
    // one that stands comes before those that have ended
    final own = rows.where((r) => r.documents[widget.kind] == widget.documentId);
    final row = own.where((r) => r.state != CounterpartState.ended).firstOrNull ?? own.firstOrNull;
    final reachable = _reachable(row);
    if (row == null && reachable.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final revision = reachable.isEmpty ? null : widget.revision;
    // a row names its own business; without one the card names the only business there is, or none of several
    final name = switch (row) {
      final r? => filmedName(ref, r.partnerId ?? r.id, r.partner),
      null => reachable.length == 1 ? reachable.values.single : null,
    };
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: KitCard(
        key: const ValueKey('counterpart-card'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    name == null ? l10n.counterpartTitleSeveral : l10n.counterpartTitle(name),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                HelpDot(l10n.featureInterWorkspaceOrdersTitle, anchor: _guideOf(row)),
              ],
            ),
            for (final words in (name == null ? [l10n.counterpartSendHintSeveral] : _standing(l10n, appFormatOf(context), row, name, revision))) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(words),
            ],
            if (row != null && name != null)
              CounterpartSyncPart(
                workspaceId: widget.workspaceId,
                order: row,
                name: name,
                draftOpen: widget.draftOpen,
                purchase: widget.purchase,
              ),
            if (_said case final words?) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                words,
                key: const ValueKey('counterpart-said'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            ..._sendButtons(l10n, row, reachable, revision),
            if (row != null && row.received) ...[
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                key: const ValueKey('counterpart-terms'),
                onPressed: () => showCounterpartProposal(
                  context,
                  workspaceId: widget.workspaceId,
                  proposal: row,
                  onItsOrder: true,
                ),
                child: Text(l10n.counterpartSeeTerms),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// A button for each business of [reachable] the current [revision] can be sent to.
  List<Widget> _sendButtons(AppLocalizations l10n, Counterpart? row, Map<String, String> reachable, int? revision) => [
    for (final MapEntry(key: partnerId, value: business) in reachable.entries)
      if (_sendLabel(l10n, row?.partnerId == partnerId ? row : null, business, revision) case final send?) ...[
        const SizedBox(height: AppSpacing.md),
        FilledButton(
          key: ValueKey(reachable.length == 1 ? 'counterpart-send' : 'counterpart-send-$partnerId'),
          onPressed: _busy ? null : () => _propose(partnerId, revision!),
          child: Text(send),
        ),
      ],
  ];

  /// The words of the send button; null when the server would refuse to send now.
  String? _sendLabel(AppLocalizations l10n, Counterpart? row, String name, int? revision) {
    if (revision == null) return null;
    return switch (row?.state) {
      null || CounterpartState.ended => l10n.counterpartSend(name),
      CounterpartState.linked || CounterpartState.unknown => null,
      _ when row!.revision != revision => l10n.counterpartSendNew,
      // a quote is changed before it goes again; an order can be settled by word of mouth and sent as it is
      CounterpartState.refused when widget.kind != CounterpartKind.quote => l10n.counterpartSendAgain,
      _ => null,
    };
  }

  /// Where the document stands, in one or two sentences.
  List<String> _standing(AppLocalizations l10n, AppFormat format, Counterpart? row, String name, int? revision) {
    final quote = widget.kind == CounterpartKind.quote;
    return switch (row) {
      null => [l10n.counterpartSendHint(name)],
      Counterpart(state: CounterpartState.proposed) => [
        l10n.counterpartWaits(name, format.dates(DateShape.date).format(row.proposedAt), '${row.version}'),
        if (revision != null && revision != row.revision) l10n.counterpartNewer(name),
      ],
      Counterpart(state: CounterpartState.linked, received: true) => [
        l10n.counterpartMadeFrom(row.terms.reference, name),
      ],
      Counterpart(state: CounterpartState.linked) => [
        // once the order is made the page itself opens it
        if (quote && row.documents[CounterpartKind.salesOrder] == null)
          l10n.counterpartAcceptedQuote(name)
        else
          l10n.counterpartAccepted(name),
      ],
      Counterpart(state: CounterpartState.refused) => [
        l10n.counterpartSentBack(name, row.reason),
        if (quote) l10n.counterpartChangeQuote(name) else l10n.counterpartChangeOrder(name),
      ],
      Counterpart(state: CounterpartState.ended) => [l10n.counterpartEnded(name)],
      Counterpart(state: CounterpartState.unknown) => const [],
    };
  }
}
