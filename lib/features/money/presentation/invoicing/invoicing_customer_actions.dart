// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3614 — a customer has an address of their own,
// `/invoices/customer/<id>`: beside the invoice list on a large window, a
// page of its own otherwise (list_detail_route.dart). The search opens a
// customer there. A customer the reader has no invoice of — one that does
// not exist, or that they may not read — is said in words.
//
// The customer's one action (remind, match, confirm) runs on the reads as
// they are when it is pressed, from the home's row and from the customer's
// page alike.
//
// The payments of a customer that wait for an invoice are a page too,
// `/invoices/to-match/<id>`, at every width: its two panes need the whole
// work area, so it is never drawn beside the list.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/feature_sheets.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/page_spec.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/parties/joined_record_view.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/record_pane_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/scoped_messenger.dart';
import '../../application/receivables.dart';
import '../../providers/money_providers.dart';
import '../../providers/money_workspace_seam.dart' show joinedRecordsProvider, memberNamesProvider;
import '../invoice_actions.dart';
import 'invoicing_live_pages.dart';
import 'invoicing_reads.dart';
import 'payments_to_match_screen.dart';

/// The address of the invoice list; an open invoice is `/invoices/<id>`.
const String invoicesPath = '/invoices';

/// The address under which a customer opens: `/invoices/customer/<id>`.
const String customersPath = '/invoices/customer';

/// The oldest of [customerId]'s [receivables] that [action] concerns, by
/// due day; null when none does.
String? _oldestConcerned(
  List<Receivable> receivables,
  String customerId,
  InvoiceAction action,
  ReminderMode mode,
) {
  final bool Function(Receivable) holds = switch (action) {
    InvoiceAction.shareReminder => (r) => reminderToShare(r, mode),
    InvoiceAction.confirmPayment => (r) => r.paymentDeclared,
    _ => (r) => r.paymentToMatch,
  };
  final theirs = [
    for (final r in receivables)
      if (r.customerId == customerId && holds(r)) r,
  ]..sort((a, b) => (a.dueOn ?? a.issuedOn).compareTo(b.dueOn ?? b.issuedOn));
  return theirs.firstOrNull?.invoiceId;
}

/// What a customer's controls open, on the reads as they are when pressed.
class CustomerActions {
  const CustomerActions(this.context, this.ref);

  final BuildContext context;
  final WidgetRef ref;

  /// The payments [customerId] made that no invoice has taken, at their
  /// address; ends when the person comes back.
  Future<void> paymentsToMatch(String customerId) =>
      context.push<void>(Routes.paymentsToMatch(Uri.encodeComponent(customerId)));

  /// Runs [customerId]'s [action] on their oldest invoice it concerns.
  /// Nobody is reminded while who holds money is not known; money held
  /// unassigned is matched from the payments, never by reminding.
  Future<void> run(String customerId, InvoiceAction action) async {
    final receivables = ref.read(invoicingReceivablesProvider);
    if (receivables == null) return;
    final money = unassignedMoneyKnown(ref.read(unassignedMoneyProvider));
    if (action == InvoiceAction.shareReminder && money == null) return;
    final holders = money?.holdersAmong(receivables) ?? const <String>{};
    if (action == InvoiceAction.match && holders.contains(customerId)) {
      await paymentsToMatch(customerId);
      return;
    }
    final rules = ref.read(dunningRulesProvider).value;
    final mode = rules != null && rules.automatic
        ? ReminderMode.automatic
        : ReminderMode.byHand;
    final id = _oldestConcerned(receivables, customerId, action, mode);
    final invoices = ref.read(shownInvoicesProvider).value ?? const []; // empty-ok: the receivables above were read from these invoices
    final invoice = invoices.where((i) => i.id == id).firstOrNull;
    if (invoice == null || !context.mounted) return;
    switch (action) {
      case InvoiceAction.shareReminder:
        await remindInvoice(context, ref, invoice);
      case InvoiceAction.match:
        await matchInvoiceToPayment(context, ref, invoice);
      case _:
        // Confirm or Not received is decided on the invoice.
        openRecord(context, invoicesPath, invoice.id);
    }
  }
}

/// The payments of the customer [customerId] that wait for an invoice, on the
/// current reads: what `/invoices/to-match/<id>` shows.
class CustomerPaymentsToMatch extends ConsumerWidget {
  const CustomerPaymentsToMatch({super.key, required this.customerId});

  final String customerId;

  /// Opens the page over the full-screen task [task] stands in (the reminder
  /// queue), which has no address: Back returns to it as it was left. What
  /// the page says is said there and goes with it.
  static Future<void> openOver(BuildContext task, String customerId) =>
      openOverTask<void>(
        task,
        (_) => ScopedMessenger(
          child: CustomerPaymentsToMatch(customerId: customerId),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = context.l10n.paymentMatchTitle;
    final business = ref.watch(invoicingBusinessProvider);
    // A reload of the address is here before the business is read.
    if (business.id.isEmpty) {
      return Scaffold(
        appBar: pageBar(context, title: title),
        body: const LoadingView(),
      );
    }
    if (!_customerKnown(ref, customerId)) {
      return _Unreadable(
        customerId: customerId,
        address: '$invoicesPath/to-match',
        bar: pageBar(context, title: title),
      );
    }
    return PaymentsToMatchScreen(
      currency: business.currency,
      customerId: customerId,
    );
  }
}

/// Whether the reader has an invoice of [customerId]; true while the invoices
/// are not read, so that nobody is called unknown too early.
bool _customerKnown(WidgetRef ref, String customerId) =>
    ref
        .watch(invoicingReceivablesProvider)
        ?.any((r) => r.customerId == customerId) ??
    true;

/// The page of an address whose customer was joined into another record, does not exist or may not be read: it says so
/// under its [bar], and leads to the record the customer went into.
class _Unreadable extends ConsumerWidget {
  const _Unreadable({required this.customerId, required this.address, required this.bar});

  final String customerId;

  /// The address before the customer's id.
  final String address;
  final PreferredSizeWidget bar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final into = ref.watch(joinedRecordsProvider).settled?.intoOf(customerId);
    return Scaffold(
      appBar: bar,
      body: into != null
          ? JoinedRecordView(
              name: ref.watch(memberNamesProvider).settled?[into],
              // without an invoice the record that stays has no page here: its own page is the one that can be read
              onOpen: () => _hasInvoices(ref, into)
                  ? moveToRecord(context, address, into)
                  : openMemberProfile(context, ref, memberId: into),
            )
          : Center(
              child: Text(
                context.l10n.searchRecordUnreadable,
                key: const ValueKey('search-record-unreadable'),
              ),
            ),
    );
  }

  /// Whether the reader has an invoice of [id] now.
  bool _hasInvoices(WidgetRef ref, String id) =>
      ref.read(invoicingReceivablesProvider)?.any((r) => r.customerId == id) ?? false;
}

/// The customer [customerId] at their address, on the current reads.
class CustomerRecord extends ConsumerWidget {
  const CustomerRecord({super.key, required this.customerId, this.onClose});

  final String customerId;

  /// Set when the customer stands beside the list: its close button.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!_customerKnown(ref, customerId)) {
      return _Unreadable(
        customerId: customerId,
        address: customersPath,
        bar: switch (onClose) {
          final close? => recordPaneBar(context, title: context.l10n.featureInvoicing, onClose: close, closeKey: const ValueKey('customer-page-close')),
          null => pageBar(context, title: context.l10n.featureInvoicing),
        },
      );
    }
    return LiveCustomerPage(
      customerId: customerId,
      onClose: onClose,
      onOpenInvoice: (id) => openRecord(context, invoicesPath, id),
      onAction: (action) =>
          CustomerActions(context, ref).run(customerId, action),
    );
  }
}
