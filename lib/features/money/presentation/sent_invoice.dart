// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where an action on an invoice starts: the page may show an invented customer, the action works on the true invoice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/trace/guarded.dart';
import '../providers/billing_customer_providers.dart';
import '../providers/invoice_book_providers.dart';
import '../providers/invoice_by_id_provider.dart';
import '../providers/recorded_billing_customers.dart';
import '../providers/recorded_invoices.dart';
import 'quotes/quote_text.dart';

/// The address [real] a mail about [invoice] goes to, as a page shows it: while the app is being filmed the one of the
/// invented customer. [filming] is asked by the page itself, so that it is drawn again when recording is switched.
String mailAddressShown(Invoice invoice, String real, {required bool filming}) =>
    mailAddressOfCustomer(real, customerId: invoice.memberId, invoiceId: invoice.id, filming: filming);

/// The same for a page that holds a line of a list and not the invoice: [customerId] is whose invoice [invoiceId] is, empty
/// when it names no member. The invented address is the one [mailAddressShown] gives, so the pages agree.
String mailAddressOfCustomer(String real, {required String customerId, required String invoiceId, required bool filming}) =>
    filming ? recordingAccessAccount(customerId.isEmpty ? invoiceId : customerId, real) : real;

/// The customer of [invoice] by the name a page shows: while the app is being filmed the invented one, the same as on the
/// invoice's own page. For a page that holds the invoice as the server sent it.
String mailNameShown(Invoice invoice, {required bool filming}) => filming
    ? recordingName(invoice.memberId.isEmpty ? invoice.id : invoice.memberId, invoice.clientName)
    : invoice.clientName;

/// The start of an action on what a page shows, with that page's context.
class SentInvoice {
  /// Errors are told on [context]; the invoices are read with [ref].
  const SentInvoice(this.context, this.ref);

  /// The page the action was started from.
  final BuildContext context;

  /// The reads of that page.
  final WidgetRef ref;

  /// The invoice behind [shown] as the server sent it; null once the person was told that it could not be read, or
  /// when the page is gone: the action then ends there.
  Future<Invoice?> of(Invoice shown) async => (await all([shown]))?.single;

  /// Whether [shown] carries the invented customer: a page keeps it when recording ends while it is open.
  static bool _invented(Invoice shown) =>
      _inventedName(shown.memberId.isEmpty ? shown.id : shown.memberId, shown.memberName);

  /// Whether [name] is the invented one of [key].
  static bool _inventedName(String key, String name) => name.isNotEmpty && recordingName(key, name) == name;

  /// Whom the goods of [shown] went to, as a delivery note prints it; null as [of].
  Future<({String name, String address})?> customerOf(Invoice shown) async {
    final sent = await of(shown);
    return sent == null ? null : (name: sent.memberName, address: sent.memberAddress);
  }

  /// The true name of the customer [subjectId] of a quote or an order, as a delivery note prints it; [shown] is what the
  /// page calls them. Null once the person was told that it could not be read, or when the page is gone.
  Future<({String name, String address})?> customerNamed(String workspaceId, String subjectId, String shown) async {
    if (!ref.read(recordingPrivacyProvider) && !_inventedName(subjectId, shown)) return (name: shown, address: '');
    String? name;
    await runGuarded(
      context,
      domain: 'money',
      message: 'the customer behind a page was not read',
      errorText: context.l10n.readStateFailed,
      action: () async {
        // with those met once, whom an order may name
        final sent = billingCustomersAsSentProvider((workspaceId: workspaceId, oneTime: true));
        final parties = await ref.read(sent.future);
        name = quoteCustomerNames(parties)[subjectId] ?? '';
      },
    );
    return switch (name) {
      final name? when context.mounted => (name: name, address: ''),
      _ => null,
    };
  }

  /// As [of], for the invoices an export is made from.
  Future<List<Invoice>?> all(List<Invoice> shown) async {
    // without a recording the shown invoices are the ones the server sent, unless the page was opened during one
    if (!ref.read(recordingPrivacyProvider) && !shown.any(_invented)) return shown;
    List<Invoice>? sent;
    await runGuarded(
      context,
      domain: 'money',
      message: 'the invoice behind a page was not read',
      errorText: context.l10n.readStateFailed,
      action: () async {
        final archive = {for (final i in await ref.read(invoicesProvider.future)) i.id: i};
        // one that is not there stops the action: a document never carries an invented name
        sent = [
          for (final i in shown)
            archive[i.id] ?? await ref.read(invoiceByIdProvider(i.id).future) ?? (throw InvoiceNotInArchive(i.id)),
        ];
      },
    );
    return context.mounted ? sent : null;
  }
}
