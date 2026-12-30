// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether an issued invoice of a linked customer reached that business, on the opened invoice, and the ways to send it.
// The words say that it was delivered and no more: what the other business did with it is not the seller's to know.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/billing_party_link.dart';
import '../../providers/credit_providers.dart' show invoicingBusinessProvider;
import '../../providers/linked_invoice_providers.dart';
import '../screens/money_view_data.dart';
import 'linked_became_note.dart';
import 'linked_delivery.dart';

/// One business an invoice can be sent to, and whether the customer is linked with others too.
typedef _Target = ({String id, String name, bool ofSeveral});

/// Where an invoice stands: the businesses it can be sent [to], and its [own] delivery to the [business] that has it, or
/// whose link has ended.
typedef _Stand = ({LinkedStanding standing, List<_Target> to, String business, LinkedInvoiceDelivery? own});

/// Where [invoice] stands with the businesses its customer is linked with. Null without the right to issue invoices, for a
/// customer without a link, and on a server that delivers nothing.
_Stand? _watchStanding(WidgetRef ref, Invoice invoice) {
  if (!MoneyViewData.mayIssueInvoices(ref)) return null;
  // links or deliveries that cannot be read say nothing here: the page never claims "not delivered" on a guess
  final links = ref.watch(linkedCustomersProvider(invoice.workspaceId)).settled;
  final deliveries = ref.watch(linkedInvoiceDeliveriesProvider(invoice.workspaceId)).settled;
  if (links == null || deliveries == null) return null;
  final standing = linkedStandingOf(
    invoice,
    links: links,
    deliveries: deliveries,
    dayOf: ref.watch(invoicingBusinessProvider).dayOf,
  );
  if (standing == null) return null;
  final customer = invoice.memberId;
  final credits = invoice.creditOfInvoiceId;
  final linked = links[customer] ?? const <BillingPartyLink>[];
  final to = linkedWaysOf(customer, links: links, deliveries: deliveries, credits: credits).to;
  final own = deliveries[invoice.id];
  final first = own ?? deliveries[credits];
  // a server that does not say where it went knows one link alone
  final has = first == null || first.business.isEmpty ? linked.firstOrNull?.business ?? '' : first.business;
  return (
    standing: standing,
    to: [
      for (final l in to)
        (
          id: l.targetWorkspaceId,
          name: linkedBusinessName(ref, customer, linked, businessId: l.targetWorkspaceId, business: l.business),
          ofSeveral: linked.length > 1,
        ),
    ],
    business: linkedBusinessName(ref, customer, linked, businessId: first?.businessId, business: has),
    own: own,
  );
}

/// Sends the invoice [invoiceId] to [target] and says what became of it; again under the same request while no answer
/// came.
Future<void> _sendInvoice(BuildContext context, String invoiceId, _Target target) {
  final sending = LinkedSending(context);
  return sending.send([
    sending.commands.parcelOf(invoiceId, target.name, businessId: target.id, ofSeveral: target.ofSeveral),
  ]);
}

/// "Send to ..." for the More menu of [invoice], when it was issued before the link: one for each business its customer is
/// linked with; nothing for any other.
List<(String, String?, VoidCallback?)> linkedSendEntries(BuildContext context, WidgetRef ref, Invoice invoice) =>
    switch (_watchStanding(ref, invoice)) {
      (standing: LinkedStanding.older, :final to, business: _, own: _) => [
        for (final target in to)
          (
            _keyOf('invoice-more-linked-send', to, target),
            context.l10n.linkedInvoiceSendTo(target.name),
            () => _sendInvoice(context, invoice.id, target),
          ),
      ],
      _ => const [],
    };

/// The key of the control that sends to [target]: [key] itself where it is the only one of [to].
String _keyOf(String key, List<_Target> to, _Target target) => to.length == 1 ? key : '$key-${target.id}';

/// "Delivered to ... · day", or "Not delivered" with "Send again", or with "Send to ..." for each business of a customer who
/// is linked with several; of a credit note that the link has ended. Nothing for an invoice that is not of a linked customer
/// or was issued before the link.
class LinkedInvoiceStanding extends ConsumerStatefulWidget {
  /// The line of [invoice]; a sheet names what closes it in [onSend], as its result is said on the page below.
  const LinkedInvoiceStanding({super.key, required this.invoice, this.onSend, this.offersOlder = false});

  final Invoice invoice;
  final VoidCallback? onSend;

  /// Whether an invoice issued before the link is offered here too, for a surface without a More menu.
  final bool offersOlder;

  @override
  ConsumerState<LinkedInvoiceStanding> createState() => _LinkedInvoiceStandingState();
}

class _LinkedInvoiceStandingState extends ConsumerState<LinkedInvoiceStanding> {
  /// Whether the invoice is on its way: it is not sent twice meanwhile.
  bool _busy = false;

  /// Sends the invoice to [target].
  Future<void> _send(_Target target) async {
    if (_busy) return;
    setState(() => _busy = true);
    final sending = _sendInvoice(context, widget.invoice.id, target);
    widget.onSend?.call();
    await sending;
    if (mounted) setState(() => _busy = false);
  }

  /// The button that sends the invoice to [target] under [label].
  Widget _button(String key, String label, _Target target) =>
      TextButton(key: ValueKey(key), onPressed: _busy ? null : () => _send(target), child: Text(label));

  /// "Send to ..." for each business of [to].
  List<Widget> _sendTo(List<_Target> to) => [
    for (final t in to) _button(_keyOf('linked-invoice-send', to, t), context.l10n.linkedInvoiceSendTo(t.name), t),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final now = _watchStanding(ref, widget.invoice);
    if (now == null) return const SizedBox.shrink();
    final (:standing, :to, :business, :own) = now;
    final dayOf = ref.watch(invoicingBusinessProvider).dayOf;
    return switch (standing) {
      LinkedStanding.delivered => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.linkedDeliveredOn(business, appFormatOf(context).dates(DateShape.date).format(dayOf(own!.at))),
            key: const ValueKey('linked-invoice-delivered'),
          ),
          LinkedBecameNote(delivery: own, business: business),
        ],
      ),
      LinkedStanding.notDelivered => Wrap(
        key: const ValueKey('linked-invoice-not-delivered'),
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          Text(l10n.linkedDeliveryNotDelivered),
          if (to.length == 1)
            _button('linked-invoice-again', l10n.linkedDeliverySendAgain, to.single)
          else
            ..._sendTo(to),
        ],
      ),
      LinkedStanding.older when widget.offersOlder => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Wrap(spacing: AppSpacing.sm, children: _sendTo(to)),
      ),
      LinkedStanding.older => const SizedBox.shrink(),
      LinkedStanding.ended => Text(l10n.linkedDeliveryEnded(business), key: const ValueKey('linked-invoice-ended')),
    };
  }
}
