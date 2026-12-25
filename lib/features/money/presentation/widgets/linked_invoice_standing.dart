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
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/billing_party_link.dart';
import '../../providers/credit_providers.dart' show invoicingBusinessProvider;
import '../../providers/linked_invoice_providers.dart';
import 'billing_party_link_texts.dart';
import 'linked_delivery.dart';

/// Where [invoice] stands with the business its customer is, that business's name, and the moment it was delivered. Null
/// without the right to issue invoices, for a customer without a link, and on a server that delivers nothing.
({LinkedStanding standing, String business, DateTime? deliveredAt})? watchLinkedStanding(WidgetRef ref, Invoice invoice) {
  if (!ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices)) return null;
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
  return (
    standing: standing,
    business: filmedName(ref, invoice.memberId, links[invoice.memberId]!.business),
    deliveredAt: deliveries[invoice.id],
  );
}

/// Sends the invoice [invoiceId] to [business] and says what became of it; again under the same request while no answer
/// came.
Future<void> sendLinkedInvoice(BuildContext context, String invoiceId, String business) {
  final sending = LinkedSending(context);
  return sending.send([sending.commands.parcelOf(invoiceId, business)]);
}

/// "Send to ..." for the More menu of [invoice], when it was issued before the link; nothing for any other.
List<(String, String?, VoidCallback?)> linkedSendEntries(BuildContext context, WidgetRef ref, Invoice invoice) =>
    switch (watchLinkedStanding(ref, invoice)) {
      (standing: LinkedStanding.older, :final business, deliveredAt: _) => [
        (
          'invoice-more-linked-send',
          context.l10n.linkedInvoiceSendTo(business),
          () => sendLinkedInvoice(context, invoice.id, business),
        ),
      ],
      _ => const [],
    };

/// "Delivered to ... · day", or "Not delivered" with "Send again"; nothing for an invoice that is not of a linked
/// customer or was issued before the link.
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

  /// Sends the invoice to [business].
  Future<void> _send(String business) async {
    if (_busy) return;
    setState(() => _busy = true);
    final sending = sendLinkedInvoice(context, widget.invoice.id, business);
    widget.onSend?.call();
    await sending;
    if (mounted) setState(() => _busy = false);
  }

  /// The button that sends the invoice to [business] under [label].
  Widget _button(String key, String label, String business) =>
      TextButton(key: ValueKey(key), onPressed: _busy ? null : () => _send(business), child: Text(label));

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final now = watchLinkedStanding(ref, widget.invoice);
    if (now == null) return const SizedBox.shrink();
    final (:standing, :business, :deliveredAt) = now;
    final dayOf = ref.watch(invoicingBusinessProvider).dayOf;
    return switch (standing) {
      LinkedStanding.delivered => Text(
        l10n.linkedDeliveredOn(business, appFormatOf(context).dates(DateShape.date).format(dayOf(deliveredAt!))),
        key: const ValueKey('linked-invoice-delivered'),
      ),
      LinkedStanding.notDelivered => Wrap(
        key: const ValueKey('linked-invoice-not-delivered'),
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        children: [
          Text(l10n.linkedDeliveryNotDelivered),
          _button('linked-invoice-again', l10n.linkedDeliverySendAgain, business),
        ],
      ),
      LinkedStanding.older when widget.offersOlder => Align(
        alignment: AlignmentDirectional.centerStart,
        child: _button('linked-invoice-send', l10n.linkedInvoiceSendTo(business), business),
      ),
      LinkedStanding.older => const SizedBox.shrink(),
    };
  }
}
