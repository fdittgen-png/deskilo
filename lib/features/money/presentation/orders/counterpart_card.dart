// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a quote, a sales order or a purchase order stands with the linked business it is for: not sent there, waiting,
// accepted, sent back, or its link ended. One state at a time, and at most one button.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/counterpart.dart';
import '../../domain/party_link.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/counterpart_providers.dart';
import '../screens/money_view_data.dart';
import '../widgets/billing_party_link_texts.dart';
import 'counterpart_answer.dart';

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
    super.key,
  });

  final String workspaceId;
  final CounterpartKind kind;
  final String documentId;
  final String partyId;

  /// The revision that can be sent now; null while the document is a draft or closed.
  final int? revision;

  @override
  ConsumerState<CounterpartCard> createState() => _CounterpartCardState();
}

/// Holds what the last answer said, and rests the button while one is on its way.
class _CounterpartCardState extends ConsumerState<CounterpartCard> {
  bool _busy = false;
  String? _said;

  /// The right the document is written with; the server asks for the same one.
  String get _right => widget.kind == CounterpartKind.purchaseOrder ? 'managePurchases' : 'issueInvoices';

  /// The name of the linked business the document is for; null when there is none.
  String? _linkedName() {
    if (widget.kind == CounterpartKind.purchaseOrder) {
      final links = ref.watch(partyLinksProvider((widget.workspaceId, PartyLinkKind.supplier))).settled;
      return links
          ?.where((l) => l.subjectId == widget.partyId && l.state == BillingPartyLinkState.confirmed)
          .firstOrNull
          ?.business;
    }
    final links = ref.watch(billingPartyLinksProvider(widget.workspaceId)).settled;
    return links
        ?.where((l) => l.subjectId == widget.partyId && l.state == BillingPartyLinkState.confirmed)
        .firstOrNull
        ?.business;
  }

  /// Sends the document's current revision, says a refusal, and reads everything again.
  Future<void> _propose(int revision) async {
    setState(() {
      _busy = true;
      _said = null;
    });
    final outcome = await ref
        .read(counterpartCommandProvider)
        .propose(widget.workspaceId, widget.kind, widget.documentId, revision);
    if (!mounted) return;
    readCounterpartsAgain(ref);
    setState(() {
      _busy = false;
      _said = counterpartSaid(context.l10n, outcome);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!MoneyViewData.gates(ref).linkedOrdersOn ||
        !MoneyViewData.purchasePermissionNames(ref).contains(_right)) {
      return const SizedBox.shrink();
    }
    // shared orders that cannot be read are none here: the document is written as ever
    final rows = ref.watch(counterpartsProvider(widget.workspaceId)).settled;
    if (rows == null) return const SizedBox.shrink();
    final row = rows.where((r) => r.documents[widget.kind] == widget.documentId).firstOrNull;
    final linked = _linkedName();
    final revision = linked == null ? null : widget.revision;
    if (row == null && revision == null) return const SizedBox.shrink();
    final l10n = context.l10n;
    final name = filmedName(ref, widget.partyId, linked ?? row?.partner ?? '');
    final send = _sendLabel(l10n, row, name, revision);
    final open = row?.documents[CounterpartKind.salesOrder];
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: KitCard(
        key: const ValueKey('counterpart-card'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.counterpartTitle(name), style: theme.textTheme.titleSmall),
            for (final words in _standing(l10n, appFormatOf(context), row, name, revision)) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(words),
            ],
            if (_said case final words?) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                words,
                key: const ValueKey('counterpart-said'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ],
            if (send != null) ...[
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                key: const ValueKey('counterpart-send'),
                onPressed: _busy ? null : () => _propose(revision!),
                child: Text(send),
              ),
            ] else if (open != null && open != widget.documentId) ...[
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                key: const ValueKey('counterpart-open'),
                onPressed: () => context.go(Routes.moneyOrder(open)),
                child: Text(l10n.counterpartOpenOrder),
              ),
            ],
          ],
        ),
      ),
    );
  }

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
        if (quote) l10n.counterpartAcceptedQuote(name) else l10n.counterpartAccepted(name),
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
