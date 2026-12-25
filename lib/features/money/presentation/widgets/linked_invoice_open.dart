// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Opening an invoice a linked business sent: the filled bill, the filled credit note, or its reading for a person who does not
// record purchases; and the list of those that wait, on the page of purchases.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/linked_invoice_take_over.dart';
import '../../domain/einvoice_inbox.dart';
import '../../domain/purchase.dart';
import '../../providers/einvoice_inbox_providers.dart';
import '../../providers/expense_schedule_providers.dart';
import 'linked_invoice_notes.dart';
import 'linked_invoice_parts.dart';
import 'linked_invoice_words.dart';
import 'purchase_dialogs.dart';
import 'supplier_credit_note_form.dart';

/// Opens delivered invoices for whoever [ref] belongs to.
class LinkedInvoiceFlow {
  const LinkedInvoiceFlow(this.ref);

  final WidgetRef ref;

  /// Opens the delivered invoice [documentId]. Once it is taken over its draft is shown, also when somebody else did it first.
  Future<void> open(BuildContext context, String workspaceId, String documentId) async {
    final l10n = context.l10n;
    LinkedInvoiceTakeOver? opened;
    final read = await runGuarded(
      context,
      domain: 'money',
      message: 'a delivered invoice was not read',
      errorText: l10n.linkedInvoiceNotRead,
      action: () async => opened = await ref.read(linkedInvoiceTakeOverProvider)(workspaceId, documentId),
    );
    final take = opened;
    if (!read || take == null || !context.mounted) return;
    final entry = take.entry;
    if (entry.purchase case final there?) return openRecordFrom(context, Routes.purchase(there.id));
    if (entry.document.status != InboxStatus.received || !ref.read(mayCapturePurchasesProvider)) {
      return showAppDialog<void>(context: context, builder: (_) => LinkedInvoiceReader(workspaceId: workspaceId, entry: take.shown));
    }
    if (entry.document.isCreditNote) {
      // a bill nobody approved yet cannot be corrected: the person chooses then
      final bill = entry.creditedPurchase;
      await showSupplierCreditNoteForm(
        context,
        workspaceId,
        billId: bill?.state == PurchaseState.approved.name ? bill!.id : null,
        delivered: take,
      );
    } else {
      await showDeliveredBillDialog(context, take);
    }
    if (!context.mounted) return;
    final answer = take.answer;
    if (answer == null) return;
    unawaited(savedTo(ref, const ['purchase_documents']));
    answer.created
        ? AppSnack.success(context, l10n.linkedInvoiceTaken(take.shown.document.number))
        : AppSnack.info(context, l10n.linkedInvoiceTakenAlready);
    openRecordFrom(context, Routes.purchase(answer.purchaseId));
  }
}

/// The invoice to be read, with nothing to press but the way out.
class LinkedInvoiceReader extends StatelessWidget {
  const LinkedInvoiceReader({required this.workspaceId, required this.entry, super.key});

  final String workspaceId;
  final LinkedInvoiceEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final document = entry.document;
    return AlertDialog(
      key: const ValueKey('linked-invoice-reader'),
      scrollable: true,
      title: Text(linkedInvoiceTitle(l10n, entry)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          Text(document.status == InboxStatus.received ? l10n.linkedInvoiceReadOnly : l10n.linkedInvoiceRefusedDecided),
          // what was decided needs no look any more
          if (document.status == InboxStatus.received)
            LinkedInvoiceNotes(workspaceId: workspaceId, entry: entry),
          Text(l10n.labelWithValue(l10n.purchasesInvoiceDate, format.isoDay(document.issueDate))),
          if (document.dueDate case final due?) Text(l10n.labelWithValue(l10n.purchasesDueDate, format.isoDay(due))),
          LinkedInvoiceLines(entry: entry),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('linked-invoice-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }
}

/// The delivered invoices that wait, above the purchases; nothing while none does. [opens] is the one to open at once, for a
/// person who came from What needs you.
class LinkedInvoicesWaiting extends ConsumerStatefulWidget {
  const LinkedInvoicesWaiting({required this.workspaceId, this.opens, super.key});

  final String workspaceId;
  final String? opens;

  @override
  ConsumerState<LinkedInvoicesWaiting> createState() => _LinkedInvoicesWaitingState();
}

class _LinkedInvoicesWaitingState extends ConsumerState<LinkedInvoicesWaiting> {
  @override
  void initState() {
    super.initState();
    _openNamed();
  }

  @override
  void didUpdateWidget(LinkedInvoicesWaiting old) {
    super.didUpdateWidget(old);
    if (old.opens != widget.opens) _openNamed();
  }

  /// Opens the invoice the address names, once the page stands. The address then forgets it: whoever comes back to the page, or
  /// makes the window wider, is not taken to the invoice a second time.
  void _openNamed() {
    final id = widget.opens;
    if (id == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // it takes the place of the address in the browser's history too, and the page keeps its state
      Router.neglect(context, () => context.replace(Routes.moneyPurchases));
      unawaited(LinkedInvoiceFlow(ref).open(context, widget.workspaceId, id));
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return switch (ref.watch(waitingLinkedInvoicesProvider(widget.workspaceId))) {
      AsyncData(:final value) when value.isEmpty => const SizedBox.shrink(),
      AsyncData(:final value) => Column(
        key: const ValueKey('linked-invoices'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(l10n.linkedInvoicesTitle, style: Theme.of(context).textTheme.titleSmall)),
              HelpDot(l10n.linkedInvoicesTitle, anchor: MoneyHelpAnchor.moneyPurchasesLinked),
            ],
          ),
          for (final d in value)
            ListTile(
              key: ValueKey('linked-invoice-${d.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text('${d.supplierName} · ${d.number}'),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    factLine(l10n, [
                      if (d.isCreditNote) l10n.supplierCreditNoteTitle,
                      format.moneyIn(d.currency).formatMinor(d.grossCents),
                      if (d.dueDate case final due?) l10n.labelWithValue(l10n.purchasesDueDate, format.isoDay(due)),
                      ?inboxOriginText(l10n, d),
                    ]),
                  ),
                  InboxToCheck(document: d),
                ],
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => LinkedInvoiceFlow(ref).open(context, widget.workspaceId, d.id),
            ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
      AsyncError(:final error) => ReadFailureBanner(
        error: error,
        onRetry: () => ref.invalidate(eInvoiceInboxProvider(widget.workspaceId)),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
